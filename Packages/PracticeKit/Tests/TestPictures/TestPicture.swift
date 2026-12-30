import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Pictures synthesized for the cover tests, of one color.
public enum TestPicture {
    /// A picture `width` by `height` pixels of one color, as `type`, drawn
    /// in `space`, sRGB unless given; with transparency, its left half
    /// clear; with an `orientation` (EXIF's 1 to 8), stored to be turned
    /// as it shows; with the image `properties` given.
    public static func make(
        as type: UTType, width: Int, height: Int, transparent: Bool = false,
        in space: CGColorSpace? = nil, orientation: Int? = nil,
        properties: [CFString: Any] = [:]
    ) throws -> Data {
        let space = try space ?? #require(CGColorSpace(name: CGColorSpace.sRGB))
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
}
