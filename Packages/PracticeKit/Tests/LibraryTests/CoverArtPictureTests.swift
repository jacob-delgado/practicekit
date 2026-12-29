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
        orientation: Int? = nil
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
        let properties = orientation.map { [kCGImagePropertyOrientation: $0] as CFDictionary }
        CGImageDestinationAddImage(destination, image, properties)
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
    func aSmallUprightJPEGOrPNGIsKeptAsItIs(type: UTType) throws {
        // Arrange
        let chosen = try Self.picture(as: type, width: 600, height: 600)

        // Act
        let cover = try CoverArt.cover(from: chosen)

        // Assert
        #expect(cover == chosen)
    }

    @Test func aLargePhotoIsMadeNoLargerThanTheLargestSide() throws {
        // Arrange: a 3000 by 2000 photo
        let chosen = try Self.picture(as: .jpeg, width: 3_000, height: 2_000)

        // Act
        let cover = try Self.read(CoverArt.cover(from: chosen))

        // Assert: its longer side at the largest, its shape kept
        #expect(cover.type == .jpeg)
        #expect(cover.width == CoverArt.largestSide)
        #expect(cover.height == 933)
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
        // Arrange: stored 400 by 200, to be turned a quarter as it shows,
        // as an iPhone stores a portrait photo
        let chosen = try Self.picture(as: .jpeg, width: 400, height: 200, orientation: 6)

        // Act
        let cover = try Self.read(CoverArt.cover(from: chosen))

        // Assert: upright as it showed, for a player that ignores how a
        // picture is stored
        #expect(cover.orientation == 1)
        #expect(cover.width == 200)
        #expect(cover.height == 400)
    }

    @Test func whatIsntAPictureIsRefused() {
        // Arrange
        let chosen = Data("not a picture".utf8)

        // Act & Assert
        #expect(throws: CoverArt.Unreadable.self) { try CoverArt.cover(from: chosen) }
    }
}
