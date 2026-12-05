import Compression
import Foundation

/// Builds small zip archives for tests: each file stored or deflated, with
/// the size it claims to have (to test a file that would inflate too far).
enum ZipFixture {
    struct File {
        let name: String
        let data: Data
        var deflated = true
        var claimedSize: Int?
    }

    static func archive(_ files: [File]) -> Data {
        var body = Data()
        var directory = Data()
        for file in files {
            let stored = file.deflated ? deflate(file.data) : file.data
            let name = Data(file.name.utf8)
            let offset = body.count
            var header = Data()
            header.append(uint32(0x0403_4B50))
            header.append(contentsOf: uint16(20) + uint16(0) + uint16(file.deflated ? 8 : 0))
            header.append(contentsOf: uint16(0) + uint16(0))
            header.append(uint32(0))
            header.append(uint32(UInt32(stored.count)))
            header.append(uint32(UInt32(file.claimedSize ?? file.data.count)))
            header.append(contentsOf: uint16(UInt16(name.count)) + uint16(0))
            body.append(header + name + stored)
            var entry = Data()
            entry.append(uint32(0x0201_4B50))
            entry.append(contentsOf: uint16(20) + uint16(20) + uint16(0))
            entry.append(contentsOf: uint16(file.deflated ? 8 : 0) + uint16(0) + uint16(0))
            entry.append(uint32(0))
            entry.append(uint32(UInt32(stored.count)))
            entry.append(uint32(UInt32(file.claimedSize ?? file.data.count)))
            entry.append(contentsOf: uint16(UInt16(name.count)) + uint16(0) + uint16(0))
            entry.append(contentsOf: uint16(0) + uint16(0))
            entry.append(uint32(0))
            entry.append(uint32(UInt32(offset)))
            directory.append(entry + name)
        }
        var end = Data()
        end.append(uint32(0x0605_4B50))
        end.append(contentsOf: uint16(0) + uint16(0))
        end.append(contentsOf: uint16(UInt16(files.count)) + uint16(UInt16(files.count)))
        end.append(uint32(UInt32(directory.count)))
        end.append(uint32(UInt32(body.count)))
        end.append(contentsOf: uint16(0))
        return body + directory + end
    }

    private static func deflate(_ data: Data) -> Data {
        var output = [UInt8](repeating: 0, count: data.count + 1024)
        let written = data.withUnsafeBytes { source -> Int in
            guard let from = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_encode_buffer(
                &output, output.count, from, data.count, nil, COMPRESSION_ZLIB)
        }
        return Data(output.prefix(written))
    }

    private static func uint16(_ value: UInt16) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8(value >> 8)]
    }

    private static func uint32(_ value: UInt32) -> Data {
        Data((0..<4).map { UInt8((value >> (8 * $0)) & 0xFF) })
    }
}
