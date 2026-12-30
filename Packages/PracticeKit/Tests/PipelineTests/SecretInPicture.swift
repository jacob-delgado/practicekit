import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Where a picture can carry what ImageIO reads no tag of, as a phone's
/// photo or a cover found online might: what a cover the library keeps,
/// or a mix carries to whoever it's shared with, must never keep
/// (Packages/PracticeKit/CLAUDE.md, *Swift style*).
enum SecretInPicture: CaseIterable, Sendable {
    /// A JPEG's comment segment, after its start.
    case jpegComment
    /// Bytes after a JPEG's end.
    case afterTheJPEGsEnd
    /// A PNG's text chunk.
    case pngText

    /// What the picture carries that no tag says.
    static let secret = Data("Harbor Road, 37.33 N 122.03 W".utf8)

    /// A 48-pixel square picture carrying ``secret`` as this says: a JPEG,
    /// or a partly clear PNG, which a cover stays.
    func picture() throws -> Data {
        switch self {
        case .jpegComment:
            let jpeg = try Self.square(as: .jpeg)
            var comment = Data([0xFF, 0xFE])
            let length = UInt16(2 + Self.secret.count)
            comment.append(contentsOf: [UInt8(length >> 8), UInt8(length & 0xFF)])
            comment.append(Self.secret)
            return jpeg.prefix(2) + comment + jpeg.dropFirst(2)
        case .afterTheJPEGsEnd:
            return try Self.square(as: .jpeg) + Self.secret
        case .pngText:
            let png = try Self.square(as: .png)
            let text = Self.chunk("tEXt", Data("Location".utf8) + Data([0]) + Self.secret)
            // Before IEND, the last chunk: its length, type and CRC.
            return png.dropLast(12) + text + png.suffix(12)
        }
    }

    /// Whether `cover` still holds ``secret``.
    static func isKept(in cover: Data) -> Bool {
        cover.range(of: secret) != nil
    }

    /// A square of one color as `type`; as PNG, its left half clear.
    private static func square(as type: UTType) throws -> Data {
        let side = 48
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let isPNG = type == .png
        let alpha: CGImageAlphaInfo = isPNG ? .premultipliedLast : .noneSkipLast
        let context = try #require(
            CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: alpha.rawValue))
        context.setFillColor(red: 0.1, green: 0.5, blue: 0.3, alpha: 1)
        context.fill(CGRect(x: isPNG ? side / 2 : 0, y: 0, width: side, height: side))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// A PNG chunk of `type` holding `body`, with its length and CRC-32.
    private static func chunk(_ type: String, _ body: Data) -> Data {
        let typed = Data(type.utf8) + body
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in typed {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
        }
        return bigEndian(UInt32(body.count)) + typed + bigEndian(~crc)
    }

    private static func bigEndian(_ value: UInt32) -> Data {
        Data([24, 16, 8, 0].map { UInt8(truncatingIfNeeded: value >> $0) })
    }
}
