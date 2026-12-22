import Foundation

/// The comments a FLAC file keeps its tags in (Vorbis comments,
/// `FIELD=value`), read and set without decoding its audio.
///
/// Core Audio writes a FLAC's comments but can't change them: it refuses
/// `kAudioFilePropertyInfoDictionary` on one. So these read and write the
/// file's metadata as the FLAC format lays it out: `fLaC`, then blocks,
/// each headed by a byte (the last block's flag, and the block's type)
/// and its length in 24 bits, big-endian; the audio follows the last.
/// The comments are the VORBIS_COMMENT block's: a vendor, then each
/// comment, every length 32-bit little-endian.
public enum FLACComments {
    /// Why a file's comments couldn't be read or set.
    public enum Failure: Error, Equatable {
        /// The file doesn't begin as a FLAC does.
        case notFLAC
        /// The file ends before its metadata does, or a comment runs past
        /// the end of its block.
        case cutShort
        /// The comments would outgrow the most a metadata block holds.
        case tooLong
    }

    /// The value of the comment `field` in the FLAC file `file`, the
    /// first one's if there are several; nil when it has none. A field's
    /// name matches whatever its case, as the format says. Reads the
    /// metadata alone, never the audio.
    public static func value(of field: String, in file: URL) throws -> String? {
        let handle = try FileHandle(forReadingFrom: file)
        defer { close(handle) }
        guard let block = try metadata(from: handle).first(where: { $0.type == commentsType })
        else { return nil }
        return try Comments(block.body).value(of: field)
    }

    /// Sets the comment `field` to `value` in the FLAC file `file`,
    /// replacing any it had, keeping every other comment and block, and
    /// the audio, as they were. The file is written anew beside itself,
    /// its audio copied a mebibyte at a time, and moved over it once
    /// whole, so one that fails leaves it as it was.
    public static func set(_ field: String, to value: String, in file: URL) throws {
        let source = try FileHandle(forReadingFrom: file)
        defer { close(source) }
        var blocks = try metadata(from: source)
        if let index = blocks.firstIndex(where: { $0.type == commentsType }) {
            var comments = try Comments(blocks[index].body)
            comments.set(field, to: value)
            blocks[index].body = comments.encoded
        } else {
            var comments = Comments()
            comments.set(field, to: value)
            // STREAMINFO comes first in every FLAC; the rest in any order.
            blocks.insert(Block(type: commentsType, body: comments.encoded), at: 1)
        }
        let copy = file.deletingLastPathComponent().appending(
            path: ".\(file.lastPathComponent).\(UUID().uuidString)")
        do {
            try Data(try encoded(blocks)).write(to: copy, options: .withoutOverwriting)
            try append(theRestOf: source, to: copy)
            _ = try FileManager.default.replaceItemAt(file, withItemAt: copy)
        } catch {
            remove(copy)
            throw error
        }
    }

    /// The VORBIS_COMMENT block's type.
    private static let commentsType: UInt8 = 4

    /// The most bytes a block holds: its length has 24 bits.
    private static let largestBlock = 0xFF_FFFF

    /// One metadata block, its header's flag for the last left out: that
    /// is the place's, set as the blocks are written.
    private struct Block {
        let type: UInt8
        var body: [UInt8]
    }

    /// The metadata blocks of the FLAC `handle` reads, leaving it at the
    /// audio after them.
    private static func metadata(from handle: FileHandle) throws -> [Block] {
        guard try handle.read(upToCount: 4) == Data("fLaC".utf8) else { throw Failure.notFLAC }
        var blocks: [Block] = []
        while true {
            let header = try read(4, from: handle)
            let length = Int(header[1]) << 16 | Int(header[2]) << 8 | Int(header[3])
            blocks.append(Block(type: header[0] & 0x7F, body: try read(length, from: handle)))
            if header[0] & 0x80 != 0 { return blocks }
        }
    }

    /// The next `count` bytes `handle` reads; throws when the file ends
    /// before them.
    private static func read(_ count: Int, from handle: FileHandle) throws -> [UInt8] {
        var bytes: [UInt8] = []
        while bytes.count < count {
            guard let data = try handle.read(upToCount: count - bytes.count), !data.isEmpty else {
                throw Failure.cutShort
            }
            bytes += data
        }
        return bytes
    }

    /// `fLaC` and `blocks`, each headed by its type and length, the last
    /// one flagged so.
    private static func encoded(_ blocks: [Block]) throws -> [UInt8] {
        var bytes = Array("fLaC".utf8)
        for (index, block) in blocks.enumerated() {
            let length = block.body.count
            guard length <= largestBlock else { throw Failure.tooLong }
            let last: UInt8 = index == blocks.indices.last ? 0x80 : 0
            bytes += [last | block.type, UInt8(length >> 16), UInt8(length >> 8 & 0xFF)]
            bytes += [UInt8(length & 0xFF)] + block.body
        }
        return bytes
    }

    /// Copies what `source` has left to read onto the end of `file`.
    private static func append(theRestOf source: FileHandle, to file: URL) throws {
        let target = try FileHandle(forWritingTo: file)
        do {
            try target.seekToEnd()
            while let chunk = try source.read(upToCount: 1 << 20), !chunk.isEmpty {
                try target.write(contentsOf: chunk)
            }
        } catch {
            close(target)
            throw error
        }
        try target.close()
    }

    /// Closes `handle`, read from or given up on: closing it loses
    /// nothing a caller needs.
    private static func close(_ handle: FileHandle) {
        do {
            try handle.close()
        } catch {
            // Nothing written through it is still wanted: see above.
        }
    }

    /// Removes `copy`, a write given up on.
    private static func remove(_ copy: URL) {
        do {
            try FileManager.default.removeItem(at: copy)
        } catch {
            // Never made, or left for want of a way to remove it: the
            // error that stopped the write is the one to say.
        }
    }
}

extension FLACComments {
    /// A VORBIS_COMMENT block's body: its vendor and each comment, kept
    /// as their bytes, so one this doesn't touch is written back as it
    /// was.
    private struct Comments {
        private var vendor: [UInt8] = []
        private var entries: [[UInt8]] = []

        /// No comments, and no vendor.
        init() {}

        /// The comments in `body`; throws when one runs past its end.
        init(_ body: [UInt8]) throws(Failure) {
            var offset = 0
            func next(_ count: Int) throws(Failure) -> ArraySlice<UInt8> {
                guard count <= body.count - offset else { throw .cutShort }
                defer { offset += count }
                return body[offset..<(offset + count)]
            }
            func length() throws(Failure) -> Int {
                try next(4).reversed().reduce(0) { $0 << 8 | Int($1) }
            }
            vendor = Array(try next(try length()))
            for _ in 0..<(try length()) {
                entries.append(Array(try next(try length())))
            }
        }

        /// The value of the first comment named `field`, whatever its
        /// case; nil with none, or one whose value isn't text.
        func value(of field: String) -> String? {
            let name = field.uppercased()
            guard let entry = entries.first(where: { Self.name(of: $0) == name }),
                let equals = entry.firstIndex(of: UInt8(ascii: "="))
            else { return nil }
            return String(bytes: entry[(equals + 1)...], encoding: .utf8)
        }

        /// Names `field` `value`: once, last, in place of every comment
        /// it named.
        mutating func set(_ field: String, to value: String) {
            let name = field.uppercased()
            entries.removeAll { Self.name(of: $0) == name }
            entries.append(Array("\(field)=\(value)".utf8))
        }

        /// The body, as the block holds it.
        var encoded: [UInt8] {
            func length(_ count: Int) -> [UInt8] {
                (0..<4).map { UInt8(truncatingIfNeeded: count >> (8 * $0)) }
            }
            return entries.reduce(length(vendor.count) + vendor + length(entries.count)) {
                $0 + length($1.count) + $1
            }
        }

        /// A comment's name, in capitals, as names match whatever their
        /// case; nil for one with no `=`, or a name that isn't text.
        private static func name(of entry: [UInt8]) -> String? {
            guard let equals = entry.firstIndex(of: UInt8(ascii: "=")) else { return nil }
            return String(bytes: entry[..<equals], encoding: .utf8)?.uppercased()
        }
    }
}
