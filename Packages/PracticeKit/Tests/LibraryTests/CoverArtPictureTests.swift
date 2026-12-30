import CoreGraphics
import Foundation
import ImageIO
import Library
import Testing
import UniformTypeIdentifiers

/// A picture chosen as a song's cover is kept small and upright: every
/// mix exported carries a copy of it.
struct CoverArtPictureTests {
    /// A picture `width` by `height` pixels of one color, as `type`; with
    /// transparency, its left half clear; with an `orientation` (EXIF's 1
    /// to 8), stored to be turned as it shows.
    private static func picture(
        as type: UTType, width: Int, height: Int, transparent: Bool = false,
        orientation: Int? = nil, properties: [CFString: Any] = [:]
    ) throws -> Data {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let alpha: CGImageAlphaInfo = transparent ? .premultipliedLast : .noneSkipLast
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: alpha.rawValue))
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: transparent ? width / 2 : 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        var stored = properties
        if let orientation { stored[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(destination, image, stored as CFDictionary)
        try #require(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// A picture as read back.
    private struct Read {
        /// What it is stored as.
        let type: UTType
        /// Its size as it shows, turned by any orientation it is stored
        /// with.
        let width: Int
        let height: Int
        /// How it is stored to be turned: EXIF's 1, upright, without one.
        let orientation: Int
    }

    /// A black PNG `side` pixels square, a bit a pixel, made byte by
    /// byte, as no drawing context makes one so large in so little
    /// memory.
    private static func blackPNG(side: Int) throws -> Data {
        let rows = Data(count: (1 + (side + 7) / 8) * side)
        var stream = Data([0x78, 0x01])
        stream.append(try (rows as NSData).compressed(using: .zlib) as Data)
        // Adler-32 of zeros: its sum stays 1, its sum of sums counts them.
        stream.append(bigEndian: UInt32(rows.count % 65_521) << 16 | 1)
        var header = Data()
        header.append(bigEndian: UInt32(side))
        header.append(bigEndian: UInt32(side))
        header.append(contentsOf: [1, 0, 0, 0, 0])
        var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        png.appendChunk("IHDR", header)
        png.appendChunk("IDAT", stream)
        png.appendChunk("IEND", Data())
        return png
    }

    /// What `picture` says of itself beside its pixels.
    private static func properties(of picture: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(picture as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    /// `picture` as read back.
    private static func read(_ picture: Data) throws -> Read {
        let source = try #require(CGImageSourceCreateWithData(picture as CFData, nil))
        let type = try #require(CGImageSourceGetType(source).flatMap { UTType($0 as String) })
        let properties = try #require(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let turned = [5, 6, 7, 8].contains(orientation)
        return Read(
            type: type, width: turned ? height : width, height: turned ? width : height,
            orientation: orientation)
    }

    @Test(arguments: [UTType.jpeg, .png])
    func aSmallUprightSquarePictureKeepsItsSize(type: UTType) throws {
        // Arrange
        let chosen = try Self.picture(as: type, width: 600, height: 600)

        // Act
        let cover = try Self.read(CoverArt.cover(from: chosen))

        // Assert: made again, as JPEG, never made larger
        #expect(cover.type == .jpeg)
        #expect(cover.width == 600)
        #expect(cover.height == 600)
        #expect(cover.orientation == 1)
    }

    /// What a picture can carry that ImageIO reads no tag of.
    enum Hidden: CaseIterable, Sendable {
        /// A place in its GPS tags, and a JPEG comment segment.
        case placeAndComment
        /// A JPEG comment segment alone.
        case comment
        /// Bytes after a JPEG's end.
        case afterTheEnd
        /// A PNG text chunk.
        case textChunk
    }

    /// What a picture carries that no tag says, as a phone's photo might.
    private static let secret = Data("Harbor Road, 37.33 N 122.03 W".utf8)

    /// A small upright square picture, the cover's own size, carrying
    /// ``secret`` as `hidden` says.
    private static func picture(hiding hidden: Hidden) throws -> Data {
        switch hidden {
        case .placeAndComment:
            let place: [CFString: Any] = [
                kCGImagePropertyGPSDictionary: [
                    kCGImagePropertyGPSLatitude: 37.33, kCGImagePropertyGPSLatitudeRef: "N",
                ]
            ]
            return try commented(picture(as: .jpeg, width: 600, height: 600, properties: place))
        case .comment:
            return try commented(picture(as: .jpeg, width: 600, height: 600))
        case .afterTheEnd:
            return try picture(as: .jpeg, width: 600, height: 600) + secret
        case .textChunk:
            let png = try picture(as: .png, width: 600, height: 600, transparent: true)
            var text = Data()
            text.appendChunk("tEXt", Data("Location".utf8) + Data([0]) + secret)
            // Before IEND, the last chunk: its length, type and CRC.
            return png.dropLast(12) + text + png.suffix(12)
        }
    }

    /// `jpeg` with ``secret`` in a comment segment after its start.
    private static func commented(_ jpeg: Data) -> Data {
        var comment = Data([0xFF, 0xFE])
        let length = UInt16(2 + secret.count)
        comment.append(contentsOf: [UInt8(length >> 8), UInt8(length & 0xFF)])
        comment.append(secret)
        return jpeg.prefix(2) + comment + jpeg.dropFirst(2)
    }

    @Test(arguments: Hidden.allCases)
    func whatAPictureCarriesBesideItsTagsIsLeftOut(hidden: Hidden) throws {
        // Arrange: ImageIO reads every tag of it as saying nothing more
        let chosen = try Self.picture(hiding: hidden)
        try #require(chosen.range(of: Self.secret) != nil)

        // Act
        let cover = try CoverArt.cover(from: chosen)

        // Assert: every mix carries its cover to whoever it's shared with
        #expect(cover.range(of: Self.secret) == nil)
        #expect(try Self.properties(of: cover)[kCGImagePropertyGPSDictionary] == nil)
    }

    @Test func aLargePhotosMiddleSquareIsKeptAtTheLargestSide() throws {
        // Arrange: a 3000 by 2000 photo
        let chosen = try Self.picture(as: .jpeg, width: 3_000, height: 2_000)

        // Act
        let cover = try Self.read(CoverArt.cover(from: chosen))

        // Assert: square, as the app shows it and a player that fits
        // rather than fills would letterbox it otherwise
        #expect(cover.type == .jpeg)
        #expect(cover.width == CoverArt.largestSide)
        #expect(cover.height == CoverArt.largestSide)
    }

    @Test(arguments: [UTType.jpeg, .png])
    func aSmallPictureNotSquareKeepsItsMiddleSquare(type: UTType) throws {
        // Arrange
        let chosen = try Self.picture(as: type, width: 600, height: 400)

        // Act
        let cover = try Self.read(CoverArt.cover(from: chosen))

        // Assert
        #expect(cover.width == 400)
        #expect(cover.height == 400)
    }

    @Test func aPanoramaIsReadNoLongerThanEightCoversSideBySide() throws {
        // Arrange: 12 times as long as it is tall, as a panorama is: read
        // at a cover's height, it would be read 16,800 pixels long
        let chosen = try Self.picture(as: .png, width: 12_000, height: 1_000)

        // Act
        let cover = try Self.read(CoverArt.cover(from: chosen))

        // Assert: its middle square, from the picture read no longer
        // than eight covers, so smaller than its own height
        let readHeight = 1_000 * 8 * CoverArt.largestSide / 12_000
        #expect(cover.width == cover.height)
        #expect(cover.width <= readHeight)
        #expect(cover.width >= readHeight - 1)
    }

    @Test func aPhotoKeepsNothingOfWhereWhenOrWithWhatItWasTaken() throws {
        // Arrange: small and upright, as a phone's photo cropped
        let chosen = try Self.picture(
            as: .jpeg, width: 600, height: 600,
            properties: [
                kCGImagePropertyGPSDictionary: [
                    kCGImagePropertyGPSLatitude: 37.33, kCGImagePropertyGPSLatitudeRef: "N",
                ],
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "iPhone"],
                kCGImagePropertyExifDictionary: [
                    kCGImagePropertyExifDateTimeOriginal: "2026:12:01 10:00:00"
                ],
            ])

        // Act
        let cover = try CoverArt.cover(from: chosen)

        // Assert: every mix carries its cover to whoever it's shared with
        let properties = try Self.properties(of: cover)
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        #expect(properties[kCGImagePropertyTIFFDictionary] == nil)
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        #expect(exif[kCGImagePropertyExifDateTimeOriginal] == nil)
    }

    @Test func aPictureOfAbsurdlyManyPixelsIsRefusedUnread() throws {
        // Arrange: 12,000 pixels square, 144 million, in a few kilobytes,
        // as a picture made to exhaust memory as it's read would be
        let chosen = try Self.blackPNG(side: 12_000)

        // Act & Assert
        #expect(throws: CoverArt.Unreadable.self) { try CoverArt.cover(from: chosen) }
    }

    @Test func aPicturesFileIsReadWhereItIs() throws {
        // Arrange
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                // Left for the system to clear with its temporary files.
            }
        }
        let png = try Self.picture(as: .png, width: 300, height: 300)
        let file = folder.appending(path: "Poster.png")
        try png.write(to: file)

        // Act
        let cover = try Self.read(CoverArt.cover(at: file))

        // Assert
        #expect(cover.width == 300)
        #expect(cover.height == 300)
    }

    @Test(arguments: [UTType.heic, .tiff])
    func anotherKindOfPictureIsSavedAsJPEG(type: UTType) throws {
        // Arrange
        let chosen = try Self.picture(as: type, width: 800, height: 800)

        // Act
        let cover = try Self.read(CoverArt.cover(from: chosen))

        // Assert
        #expect(cover.type == .jpeg)
        #expect(cover.width == 800)
    }

    @Test func aPartlyClearPictureIsSavedAsPNG() throws {
        // Arrange: a TIFF whose left half is clear
        let chosen = try Self.picture(as: .tiff, width: 500, height: 500, transparent: true)

        // Act
        let cover = try Self.read(CoverArt.cover(from: chosen))

        // Assert: PNG keeps what JPEG can't
        #expect(cover.type == .png)
    }

    @Test func aPhotoStoredOnItsSideIsSavedUpright() throws {
        // Arrange: stored 300 by 300, to be turned a quarter as it shows,
        // as an iPhone stores a portrait photo
        let chosen = try Self.picture(as: .jpeg, width: 300, height: 300, orientation: 6)

        // Act
        let cover = try Self.read(CoverArt.cover(from: chosen))

        // Assert: upright as it showed, for a player that ignores how a
        // picture is stored
        #expect(cover.orientation == 1)
        #expect(cover.width == 300)
    }

    @Test func whatIsntAPictureIsRefused() {
        // Arrange
        let chosen = Data("not a picture".utf8)

        // Act & Assert
        #expect(throws: CoverArt.Unreadable.self) { try CoverArt.cover(from: chosen) }
    }
}

extension Data {
    /// Appends `value`, its most significant byte first.
    fileprivate mutating func append(bigEndian value: UInt32) {
        append(contentsOf: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: value >> $0) })
    }

    /// Appends a PNG chunk of `type` holding `body`, with its length and
    /// its CRC-32.
    fileprivate mutating func appendChunk(_ type: String, _ body: Data) {
        append(bigEndian: UInt32(body.count))
        let typed = Data(type.utf8) + body
        append(typed)
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in typed {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
        }
        append(bigEndian: ~crc)
    }
}
