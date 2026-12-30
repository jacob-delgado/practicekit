import Foundation

/// PNG files made byte by byte, as a test needs some no drawing context makes:
/// one of absurdly many pixels in a few kilobytes, or one carrying a
/// chunk no tag says.
public enum PNGBytes {
    /// A black PNG `side` pixels square, a bit a pixel: a few kilobytes,
    /// however many pixels, as a picture made to exhaust memory as it's
    /// read would be.
    public static func black(side: Int) throws -> Data {
        let rows = Data(count: (1 + (side + 7) / 8) * side)
        var stream = Data([0x78, 0x01])
        stream.append(try (rows as NSData).compressed(using: .zlib) as Data)
        // Adler-32 of zeros: its sum stays 1, its sum of sums counts them.
        stream.append(bigEndian(UInt32(rows.count % 65_521) << 16 | 1))
        let header =
            bigEndian(UInt32(side)) + bigEndian(UInt32(side)) + Data([1, 0, 0, 0, 0])
        return Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + chunk("IHDR", header)
            + chunk("IDAT", stream) + chunk("IEND", Data())
    }

    /// A PNG chunk of `type` holding `body`, with its length and CRC-32.
    public static func chunk(_ type: String, _ body: Data) -> Data {
        let typed = Data(type.utf8) + body
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in typed {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
        }
        return bigEndian(UInt32(body.count)) + typed + bigEndian(~crc)
    }

    /// `value`, its most significant byte first.
    public static func bigEndian(_ value: UInt32) -> Data {
        Data([24, 16, 8, 0].map { UInt8(truncatingIfNeeded: value >> $0) })
    }
}
