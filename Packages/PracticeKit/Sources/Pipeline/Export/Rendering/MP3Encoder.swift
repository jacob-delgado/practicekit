import Audio
internal import CLAME
import Foundation

/// Writes MP3 with LAME (LGPL): VBR at LAME's top quality (V0) with ID3v2
/// tags. LAME is its own dynamic library (the LAME package's product,
/// embedded in the app), linked here and called through its C module, so
/// it stays a separate, replaceable library.
public enum MP3Encoder {
    /// Why an MP3 could not be written.
    public enum Failure: Error, Equatable {
        /// LAME refused the audio or its settings.
        case encodingFailed
        /// LAME refused the cover art: it takes only JPEG, PNG and GIF.
        case artworkRefused
    }

    /// The ID3 tags to write.
    public struct Tags: Equatable, Sendable {
        /// The title.
        public var title: String?
        /// The artist.
        public var artist: String?
        /// The album.
        public var album: String?
        /// Cover art, as JPEG, PNG or GIF, the pictures LAME takes.
        public var artwork: Data?

        /// Tags with whatever is known.
        public init(
            title: String? = nil, artist: String? = nil, album: String? = nil,
            artwork: Data? = nil
        ) {
            self.title = title
            self.artist = artist
            self.album = album
            self.artwork = artwork
        }
    }

    /// Writes `audio` (mono or stereo) to `url` as MP3 with `tags`.
    /// Throws ``Failure`` when LAME refuses the audio or the artwork, and
    /// the file system's own error, such as a full disk, when the file
    /// can't be written.
    public static func write(_ audio: AudioSamples, to url: URL, tags: Tags) throws {
        try LAME.encode(audio, tags: tags).write(to: url, options: .atomic)
    }

    /// Writes the MP3 at `source` to `destination` with `tags` in place of
    /// its ID3v2 tag, its frames byte for byte as they were: the audio
    /// isn't encoded again. Throws as ``write(_:to:tags:)`` does, and the
    /// file system's error when `source` can't be read.
    public static func retag(_ source: URL, as destination: URL, tags: Tags) throws {
        let file = try Data(contentsOf: source)
        let frames = file.dropFirst(tagLength(of: file))
        try (Data(try LAME.tag(tags)) + frames).write(to: destination, options: .atomic)
    }

    /// How many bytes the ID3v2 tag `file` opens with takes, its header
    /// and any footer included; 0 for a file that opens with none.
    private static func tagLength(of file: Data) -> Int {
        let header = [UInt8](file.prefix(10))
        guard header.count == 10, header[0...2].elementsEqual("ID3".utf8) else { return 0 }
        // The size is four bytes of seven bits each, after the flags.
        let size = header[6...9].reduce(0) { $0 << 7 | Int($1 & 0x7F) }
        let footer = header[5] & 0x10 != 0 ? 10 : 0
        return min(file.count, 10 + size + footer)
    }
}

extension MP3Encoder {
    /// MP3s made by LAME's own functions, each encoder opened for one file
    /// and closed with it.
    private enum LAME {
        /// The whole MP3: the ID3v2 tag, then the frames, whose first (the
        /// Info frame LAME reserves) is filled in once the length is known.
        static func encode(_ audio: AudioSamples, tags: Tags) throws(Failure) -> Data {
            guard let left = audio.channels.first, (1...2).contains(audio.channels.count),
                let sampleRate = Int32(exactly: audio.sampleRate), let encoder = lame_init()
            else { throw .encodingFailed }
            defer { lame_close(encoder) }
            guard lame_set_in_samplerate(encoder, sampleRate) == 0,
                lame_set_num_channels(encoder, Int32(audio.channels.count)) == 0,
                lame_set_VBR(encoder, vbr_default) == 0, lame_set_VBR_quality(encoder, 0) == 0
            else { throw .encodingFailed }
            try applyTags(tags, to: encoder)
            guard lame_init_params(encoder) >= 0 else { throw .encodingFailed }
            var output = Data(tag(of: encoder))
            let infoOffset = output.count
            let right = audio.channels.count == 2 ? audio.channels[1] : left
            output.append(try frames(of: left, right, by: encoder))
            let info = try infoFrame(of: encoder)
            if !info.isEmpty, infoOffset + info.count <= output.count {
                output.replaceSubrange(infoOffset..<infoOffset + info.count, with: info)
            }
            return output
        }

        /// Every frame of the two channels, the last flushed.
        private static func frames(
            of left: [Float], _ right: [Float], by encoder: lame_t
        ) throws(Failure) -> Data {
            let samplesPerCall = 1_152 * 4
            // lame.h's worst case for one call: 1.25 bytes a sample and 7,200
            // more, which also holds the flush's 7,200.
            var buffer = [UInt8](repeating: 0, count: samplesPerCall * 5 / 4 + 7_200)
            var output = Data()
            var start = 0
            while start < left.count {
                let count = min(samplesPerCall, left.count - start)
                let written = left[start..<start + count].withUnsafeBufferPointer { leftPart in
                    right[start..<start + count].withUnsafeBufferPointer { rightPart in
                        lame_encode_buffer_ieee_float(
                            encoder, leftPart.baseAddress, rightPart.baseAddress, Int32(count),
                            &buffer, Int32(buffer.count))
                    }
                }
                guard written >= 0 else { throw .encodingFailed }
                output.append(contentsOf: buffer[0..<Int(written)])
                start += count
            }
            let tail = lame_encode_flush(encoder, &buffer, Int32(buffer.count))
            guard tail >= 0 else { throw .encodingFailed }
            output.append(contentsOf: buffer[0..<Int(tail)])
            return output
        }

        /// The Info frame once every frame is written, or none when LAME
        /// writes none. LAME answers a buffer too small with the size it
        /// needs, which would be a bigger frame than MP3 has.
        private static func infoFrame(of encoder: lame_t) throws(Failure) -> [UInt8] {
            var info = [UInt8](repeating: 0, count: 2_880)
            let count = lame_get_lametag_frame(encoder, &info, info.count)
            guard count <= info.count else { throw .encodingFailed }
            return Array(info[0..<count])
        }

        /// The ID3v2 tag holding `tags`, alone, as ``encode(_:tags:)``
        /// writes it.
        static func tag(_ tags: Tags) throws(Failure) -> [UInt8] {
            guard let encoder = lame_init() else { throw .encodingFailed }
            defer { lame_close(encoder) }
            try applyTags(tags, to: encoder)
            guard lame_init_params(encoder) >= 0 else { throw .encodingFailed }
            return tag(of: encoder)
        }

        /// Sets `tags` for the ID3v2 tag `encoder` writes, throwing
        /// ``Failure/artworkRefused`` for artwork LAME won't take, which it
        /// would otherwise leave out unsaid.
        private static func applyTags(_ tags: Tags, to encoder: lame_t) throws(Failure) {
            lame_set_write_id3tag_automatic(encoder, 0)
            id3tag_init(encoder)
            id3tag_v2_only(encoder)
            if let title = tags.title { id3tag_set_title(encoder, title) }
            if let artist = tags.artist { id3tag_set_artist(encoder, artist) }
            if let album = tags.album { id3tag_set_album(encoder, album) }
            if let artwork = tags.artwork {
                let answer = artwork.withUnsafeBytes { bytes in
                    id3tag_set_albumart(encoder, bytes.baseAddress, bytes.count)
                }
                guard answer == 0 else { throw .artworkRefused }
            }
        }

        private static func tag(of encoder: lame_t) -> [UInt8] {
            let size = lame_get_id3v2_tag(encoder, nil, 0)
            guard size > 0 else { return [] }
            var bytes = [UInt8](repeating: 0, count: size)
            return lame_get_id3v2_tag(encoder, &bytes, size) == size ? bytes : []
        }
    }
}
