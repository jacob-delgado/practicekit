import Compression
import Foundation

/// Reads files out of a zip archive, as compressed MusicXML (.mxl) and
/// Guitar Pro 7/8 (.gp) files are: stored or deflated entries, no ZIP64 or
/// encryption. An entry is never inflated past ``largest``.
struct ZipArchive {
    /// Why an archive couldn't be read.
    enum Failure: Error, Equatable {
        case notAZip
        case unsupported(String)
        case tooLarge(String)
    }

    /// The largest file read out: well above any tab, well below harm.
    static let largest = 64 * 1024 * 1024

    private struct Entry {
        let method: UInt16
        let compressedSize: Int
        let size: Int
        let headerOffset: Int
    }

    private let data: Data
    private let entries: [String: Entry]

    /// The archive in `data`.
    init(_ bytes: Data) throws {
        // A copy that starts at index 0, so offsets read from the archive
        // index it directly.
        let data = Data(bytes)
        self.data = data
        guard data.count >= 22 else { throw Failure.notAZip }
        // The end record is in the last 64 KiB plus its own 22 bytes.
        let earliest = max(0, data.count - 22 - 65_535)
        guard
            let end = stride(from: data.count - 22, through: earliest, by: -1).first(where: {
                Self.uint32(data, $0) == 0x0605_4B50
            })
        else { throw Failure.notAZip }
        let count = Int(Self.uint16(data, end + 10))
        var offset = Int(Self.uint32(data, end + 16))
        var entries: [String: Entry] = [:]
        for _ in 0..<count {
            guard offset + 46 <= data.count, Self.uint32(data, offset) == 0x0201_4B50 else {
                throw Failure.notAZip
            }
            let nameLength = Int(Self.uint16(data, offset + 28))
            let extraLength = Int(Self.uint16(data, offset + 30))
            let commentLength = Int(Self.uint16(data, offset + 32))
            guard offset + 46 + nameLength <= data.count else { throw Failure.notAZip }
            let name =
                String(bytes: data[(offset + 46)..<(offset + 46 + nameLength)], encoding: .utf8)
                ?? ""
            entries[name] = Entry(
                method: Self.uint16(data, offset + 10),
                compressedSize: Int(Self.uint32(data, offset + 20)),
                size: Int(Self.uint32(data, offset + 24)),
                headerOffset: Int(Self.uint32(data, offset + 42)))
            offset += 46 + nameLength + extraLength + commentLength
        }
        self.entries = entries
    }

    /// The names of the files inside.
    var names: [String] { entries.keys.sorted() }

    /// The file named `name`, or nil when there's none.
    func file(_ name: String) throws -> Data? {
        guard let entry = entries[name] else { return nil }
        guard entry.size <= Self.largest else { throw Failure.tooLarge(name) }
        let header = entry.headerOffset
        guard header + 30 <= data.count, Self.uint32(data, header) == 0x0403_4B50 else {
            throw Failure.notAZip
        }
        let start =
            header + 30 + Int(Self.uint16(data, header + 26)) + Int(Self.uint16(data, header + 28))
        guard start + entry.compressedSize <= data.count else { throw Failure.notAZip }
        let stored = data[start..<(start + entry.compressedSize)]
        switch entry.method {
        case 0: return Data(stored)
        case 8: return try Self.inflate(stored, size: entry.size, name: name)
        default: throw Failure.unsupported(name)
        }
    }

    private static func inflate(_ stored: Data, size: Int, name: String) throws -> Data {
        guard size > 0 else { return Data() }
        var output = Data(count: size)
        let written = output.withUnsafeMutableBytes { target in
            stored.withUnsafeBytes { source -> Int in
                guard let into = target.bindMemory(to: UInt8.self).baseAddress,
                    let from = source.bindMemory(to: UInt8.self).baseAddress
                else { return 0 }
                return compression_decode_buffer(
                    into, size, from, stored.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written == size else { throw Failure.unsupported(name) }
        return output
    }

    private static func uint16(_ data: Data, _ offset: Int) -> UInt16 {
        guard offset + 2 <= data.count else { return 0 }
        let start = data.startIndex + offset
        return UInt16(data[start]) | UInt16(data[start + 1]) << 8
    }

    private static func uint32(_ data: Data, _ offset: Int) -> UInt32 {
        guard offset + 4 <= data.count else { return 0 }
        let start = data.startIndex + offset
        return (0..<4).reduce(0) { $0 | UInt32(data[start + $1]) << (8 * $1) }
    }
}
