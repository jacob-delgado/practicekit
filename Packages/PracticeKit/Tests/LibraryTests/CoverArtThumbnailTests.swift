import CoreGraphics
import Foundation
import ImageIO
import Library
import TestPictures
import Testing
import UniformTypeIdentifiers

/// Covers decoded at the size they're drawn, never whole.
struct CoverArtThumbnailTests {
    /// A PNG `width` by `height` pixels of one color, at `url`.
    private static func writePNG(width: Int, height: Int, to url: URL) throws {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.9, green: 0.5, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    @Test func aCoverIsDecodedNoLargerThanItIsDrawn() async throws {
        // Arrange: a wide 512 by 256 cover
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let cover = folder.url.appending(path: "cover.png")
        try Self.writePNG(width: 512, height: 256, to: cover)

        // Act: drawn 36 pixels across, an 18-point row on a Retina screen
        let image = try await CoverArt.thumbnail(of: cover, fitting: 36)

        // Assert: its longer side fits, its shape kept
        #expect(image.width == 36)
        #expect(image.height == 18)
    }

    /// A cover of more pixels than a camera's photo, in a few kilobytes,
    /// as one made to exhaust memory as it's read would be, kept by a
    /// library as it came, is refused before it is read whole, as every
    /// cover read is.
    @Test func aCoverOfAbsurdlyManyPixelsIsntDrawn() async throws {
        // Arrange: 12,000 pixels square, 144 million
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let cover = folder.url.appending(path: "cover.png")
        try PNGBytes.black(side: 12_000).write(to: cover)

        // Act & Assert
        await #expect(throws: CoverArt.Unreadable.self) {
            try await CoverArt.thumbnail(of: cover, fitting: 36)
        }
    }

    @Test func aCoverThatIsntAnImageCantBeDrawn() async throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let cover = try folder.write("not an image", at: "cover.jpg")

        // Act & Assert
        await #expect(throws: CoverArt.Unreadable.self) {
            try await CoverArt.thumbnail(of: cover, fitting: 36)
        }
    }
}
