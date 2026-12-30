import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Where a picture can carry what ImageIO reads no tag of, as a phone's
/// photo or a cover found online might: what a cover the library keeps,
/// or a mix carries to whoever it's shared with, must never keep
/// (Packages/PracticeKit/CLAUDE.md, *Swift style*).
public enum SecretInPicture: CaseIterable, Sendable {
    /// A JPEG's comment segment, after its start.
    case jpegComment
    /// Bytes after a JPEG's end.
    case afterTheJPEGsEnd
    /// A PNG's text chunk.
    case pngText
    /// A tag of its color profile, as a profile's description or a
    /// private tag may carry.
    case colorProfile
    /// Where a phone's photo was taken, in its GPS tags.
    case location

    /// What the picture carries that no tag says, as text.
    private static let secretText = "Harbor Road, 37.33 N 122.03 W"
    /// What the picture carries that no tag says.
    public static let secret = Data(secretText.utf8)

    /// A square picture `side` pixels wide carrying ``secret`` as this
    /// says: a JPEG, or a partly clear PNG, which a cover stays.
    public func picture(side: Int = 48) throws -> Data {
        let square = { (type: UTType, space: CGColorSpace?, tagged: [CFString: Any]) in
            try TestPicture.make(
                as: type, width: side, height: side, transparent: type == .png, in: space,
                properties: tagged)
        }
        switch self {
        case .jpegComment:
            let jpeg = try square(.jpeg, nil, [:])
            var comment = Data([0xFF, 0xFE])
            let length = UInt16(2 + Self.secret.count)
            comment.append(contentsOf: [UInt8(length >> 8), UInt8(length & 0xFF)])
            comment.append(Self.secret)
            return jpeg.prefix(2) + comment + jpeg.dropFirst(2)
        case .afterTheJPEGsEnd:
            return try square(.jpeg, nil, [:]) + Self.secret
        case .pngText:
            let png = try square(.png, nil, [:])
            let text = PNGBytes.chunk("tEXt", Data("Location".utf8) + Data([0]) + Self.secret)
            // Before IEND, the last chunk: its length, type and CRC.
            return png.dropLast(12) + text + png.suffix(12)
        case .colorProfile:
            return try square(.jpeg, Self.profileCarryingTheSecret(), [:])
        case .location:
            return try square(.jpeg, nil, Self.whereTaken)
        }
    }

    /// Whether `cover` still holds ``secret``.
    public static func isKept(in cover: Data) -> Bool {
        cover.range(of: secret) != nil
    }

    /// GPS tags of where a photo was taken, the place named by ``secret``
    /// in a text tag ImageIO writes as it is (its map datum's).
    private static var whereTaken: [CFString: Any] {
        [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 37.33, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 122.03, kCGImagePropertyGPSLongitudeRef: "W",
                kCGImagePropertyGPSMapDatum: secretText,
            ]
        ]
    }

    /// sRGB's profile with a text tag of its own holding ``secret``: one
    /// more entry in its table, every tag after it moved along, and the
    /// text at its end.
    private static func profileCarryingTheSecret() throws -> CGColorSpace {
        let sRGB = try #require(CGColorSpace(name: CGColorSpace.sRGB)?.copyICCData()) as Data
        var profile = [UInt8](sRGB)
        let tags = Self.word(at: 128, in: profile)
        let tableEnd = 132 + 12 * tags
        for entry in 0..<tags {
            let offset = 132 + 12 * entry + 4
            Self.setWord(Self.word(at: offset, in: profile) + 12, at: offset, in: &profile)
        }
        let padding = (4 - profile.count % 4) % 4
        let text = Array("text".utf8) + [0, 0, 0, 0] + Array(secret) + [0]
        let entry = Array("pkSc".utf8) + [UInt8](repeating: 0, count: 8)
        profile =
            Array(profile[..<tableEnd]) + entry + Array(profile[tableEnd...])
            + [UInt8](repeating: 0, count: padding)
        Self.setWord(profile.count, at: tableEnd + 4, in: &profile)
        Self.setWord(text.count, at: tableEnd + 8, in: &profile)
        profile += text
        Self.setWord(tags + 1, at: 128, in: &profile)
        Self.setWord(profile.count, at: 0, in: &profile)
        // The profile's ID, a checksum of the rest: none, as the rest changed.
        profile.replaceSubrange(84..<100, with: [UInt8](repeating: 0, count: 16))
        return try #require(CGColorSpace(iccData: Data(profile) as CFData))
    }

    /// The big-endian 32-bit number at `offset` in `bytes`.
    private static func word(at offset: Int, in bytes: [UInt8]) -> Int {
        bytes[offset..<offset + 4].reduce(0) { $0 << 8 | Int($1) }
    }

    /// Sets the big-endian 32-bit number at `offset` in `bytes`.
    private static func setWord(_ value: Int, at offset: Int, in bytes: inout [UInt8]) {
        for index in 0..<4 {
            bytes[offset + index] = UInt8(truncatingIfNeeded: value >> (24 - 8 * index))
        }
    }
}
