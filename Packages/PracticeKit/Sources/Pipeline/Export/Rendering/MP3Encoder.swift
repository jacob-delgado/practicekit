import Audio
import Darwin
import Foundation

/// Writes MP3 with LAME (LGPL): VBR at LAME's top quality (V0) with ID3v2
/// tags. LAME is never linked here: the app links
/// its own libLAME (embedded, so it stays a separate, replaceable library)
/// and this looks its functions up in the running program by name. Without
/// it, MP3 is simply not offered.
public enum MP3Encoder {
    /// Why an MP3 could not be written.
    public enum Failure: Error, Equatable {
        /// LAME is not in the running program.
        case lameMissing
        /// LAME refused the audio or its settings.
        case encodingFailed
    }

    /// The ID3 tags to write.
    public struct Tags: Equatable, Sendable {
        /// The title.
        public var title: String?
        /// The artist.
        public var artist: String?
        /// The album.
        public var album: String?
        /// Cover art, as JPEG or PNG.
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

    /// Whether LAME is there to write MP3.
    public static var isAvailable: Bool { LAME.shared != nil }

    /// Writes `audio` (mono or stereo) to `url` as MP3 with `tags`.
    /// Throws ``Failure`` when LAME is missing or refuses the audio, and
    /// the file system's own error, such as a full disk, when the file
    /// can't be written.
    public static func write(_ audio: AudioSamples, to url: URL, tags: Tags) throws {
        guard let lame = LAME.shared else { throw Failure.lameMissing }
        try lame.encode(audio, tags: tags).write(to: url, options: .atomic)
    }

    /// Writes the MP3 at `source` to `destination` with `tags` in place of
    /// its ID3v2 tag, its frames byte for byte as they were: the audio
    /// isn't encoded again. Throws as ``write(_:to:tags:)`` does, and the
    /// file system's error when `source` can't be read.
    public static func retag(_ source: URL, as destination: URL, tags: Tags) throws {
        guard let lame = LAME.shared else { throw Failure.lameMissing }
        let file = try Data(contentsOf: source)
        let frames = file.dropFirst(tagLength(of: file))
        try (Data(try lame.tag(tags)) + frames).write(to: destination, options: .atomic)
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

/// LAME's functions, found by name in the running program.
private struct LAME: Sendable {
    typealias Handle = OpaquePointer
    let initialize: @convention(c) () -> Handle?
    let close: @convention(c) (Handle) -> Int32
    let setInputRate: @convention(c) (Handle, Int32) -> Int32
    let setChannels: @convention(c) (Handle, Int32) -> Int32
    let setVBR: @convention(c) (Handle, Int32) -> Int32
    let setVBRQuality: @convention(c) (Handle, Float) -> Int32
    let setAutomaticTags: @convention(c) (Handle, Int32) -> Void
    let initializeParameters: @convention(c) (Handle) -> Int32
    let encode:
        @convention(c) (
            Handle, UnsafePointer<Float>?, UnsafePointer<Float>?, Int32,
            UnsafeMutablePointer<UInt8>?, Int32
        ) -> Int32
    let flush: @convention(c) (Handle, UnsafeMutablePointer<UInt8>?, Int32) -> Int32
    let infoFrame: @convention(c) (Handle, UnsafeMutablePointer<UInt8>?, Int) -> Int
    let initializeTags: @convention(c) (Handle) -> Void
    let version2Only: @convention(c) (Handle) -> Void
    let setTitle: @convention(c) (Handle, UnsafePointer<CChar>?) -> Void
    let setArtist: @convention(c) (Handle, UnsafePointer<CChar>?) -> Void
    let setAlbum: @convention(c) (Handle, UnsafePointer<CChar>?) -> Void
    let setArtwork: @convention(c) (Handle, UnsafePointer<CChar>?, Int) -> Int32
    let tagBytes: @convention(c) (Handle, UnsafeMutablePointer<UInt8>?, Int) -> Int

    static let shared = LAME()

    /// LAME's "vbr_mtrh", its default and best VBR mode.
    private static let vbrDefault: Int32 = 4

    private init?() {
        do {
            initialize = try Self.find("lame_init")
            close = try Self.find("lame_close")
            setInputRate = try Self.find("lame_set_in_samplerate")
            setChannels = try Self.find("lame_set_num_channels")
            setVBR = try Self.find("lame_set_VBR")
            setVBRQuality = try Self.find("lame_set_VBR_quality")
            setAutomaticTags = try Self.find("lame_set_write_id3tag_automatic")
            initializeParameters = try Self.find("lame_init_params")
            encode = try Self.find("lame_encode_buffer_ieee_float")
            flush = try Self.find("lame_encode_flush")
            infoFrame = try Self.find("lame_get_lametag_frame")
            initializeTags = try Self.find("id3tag_init")
            version2Only = try Self.find("id3tag_v2_only")
            setTitle = try Self.find("id3tag_set_title")
            setArtist = try Self.find("id3tag_set_artist")
            setAlbum = try Self.find("id3tag_set_album")
            setArtwork = try Self.find("id3tag_set_albumart")
            tagBytes = try Self.find("lame_get_id3v2_tag")
        } catch {
            return nil
        }
    }

    private struct Missing: Error {}

    /// The function `name` in an image already loaded (RTLD_DEFAULT, the
    /// app's libLAME included); nothing is loaded from a path here.
    private static func find<Function>(_ name: String) throws(Missing) -> Function {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else {
            throw Missing()
        }
        return unsafeBitCast(symbol, to: Function.self)
    }

    /// The whole MP3: the ID3v2 tag, then the frames, whose first (the
    /// Info frame LAME reserves) is filled in once the length is known.
    func encode(_ audio: AudioSamples, tags: MP3Encoder.Tags) throws(MP3Encoder.Failure) -> Data {
        guard let left = audio.channels.first, (1...2).contains(audio.channels.count),
            let handle = initialize()
        else { throw .encodingFailed }
        defer { _ = close(handle) }
        _ = setInputRate(handle, Int32(audio.sampleRate))
        _ = setChannels(handle, Int32(audio.channels.count))
        _ = setVBR(handle, Self.vbrDefault)
        _ = setVBRQuality(handle, 0)
        applyTags(tags, to: handle)
        guard initializeParameters(handle) >= 0 else { throw .encodingFailed }
        var output = Data(tag(of: handle))
        let infoOffset = output.count
        let right = audio.channels.count == 2 ? audio.channels[1] : left
        var buffer = [UInt8](repeating: 0, count: 1_152 * 5 / 4 + 7_200)
        let chunk = 1_152 * 4
        var start = 0
        while start < left.count {
            let count = min(chunk, left.count - start)
            let written = left[start..<start + count].withUnsafeBufferPointer { leftPart in
                right[start..<start + count].withUnsafeBufferPointer { rightPart in
                    encode(
                        handle, leftPart.baseAddress, rightPart.baseAddress, Int32(count), &buffer,
                        Int32(buffer.count))
                }
            }
            guard written >= 0 else { throw .encodingFailed }
            output.append(contentsOf: buffer[0..<Int(written)])
            start += count
        }
        let tail = flush(handle, &buffer, Int32(buffer.count))
        guard tail >= 0 else { throw .encodingFailed }
        output.append(contentsOf: buffer[0..<Int(tail)])
        var info = [UInt8](repeating: 0, count: 2_880)
        let infoCount = infoFrame(handle, &info, info.count)
        if infoCount > 0, infoOffset + infoCount <= output.count {
            output.replaceSubrange(infoOffset..<infoOffset + infoCount, with: info[0..<infoCount])
        }
        return output
    }

    /// The ID3v2 tag holding `tags`, alone, as ``encode(_:tags:)``
    /// writes it.
    func tag(_ tags: MP3Encoder.Tags) throws(MP3Encoder.Failure) -> [UInt8] {
        guard let handle = initialize() else { throw .encodingFailed }
        defer { _ = close(handle) }
        applyTags(tags, to: handle)
        guard initializeParameters(handle) >= 0 else { throw .encodingFailed }
        return tag(of: handle)
    }

    private func applyTags(_ tags: MP3Encoder.Tags, to handle: Handle) {
        setAutomaticTags(handle, 0)
        initializeTags(handle)
        version2Only(handle)
        if let title = tags.title { setTitle(handle, title) }
        if let artist = tags.artist { setArtist(handle, artist) }
        if let album = tags.album { setAlbum(handle, album) }
        if let artwork = tags.artwork {
            _ = artwork.withUnsafeBytes { bytes in
                setArtwork(handle, bytes.bindMemory(to: CChar.self).baseAddress, bytes.count)
            }
        }
    }

    private func tag(of handle: Handle) -> [UInt8] {
        let size = tagBytes(handle, nil, 0)
        guard size > 0 else { return [] }
        var bytes = [UInt8](repeating: 0, count: size)
        return tagBytes(handle, &bytes, size) == size ? bytes : []
    }
}
