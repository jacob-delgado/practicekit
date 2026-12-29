import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension CoverArt {
    /// The longest side, in pixels, a cover chosen or converted is kept
    /// at. Each of a song's mixes carries its own copy, a song a dozen or
    /// more, and a phone at its widest or a car's screen shows a cover at
    /// not much more, so a photo's 4000 pixels would make every mix
    /// megabytes larger for nothing anyone sees.
    public static let largestSide = 1400

    /// `picture`, a picture a person chose, as a song's cover: a JPEG or
    /// PNG as it is when it is upright and no larger than
    /// ``largestSide``, any other made so (``converted(_:)``). Throws
    /// ``Unreadable`` when it isn't a picture ImageIO reads whole.
    public static func cover(from picture: Data) throws(Unreadable) -> Data {
        guard let source = CGImageSourceCreateWithData(picture as CFData, nil),
            CGImageSourceGetStatus(source) == .statusComplete,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw Unreadable() }
        let isUpright = (properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1
        if let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
            type.conforms(to: .jpeg) || type.conforms(to: .png),
            isUpright, max(width, height) <= largestSide
        {
            return picture
        }
        return try converted(source)
    }

    /// The picture `source` reads, as JPEG, or as PNG where it is partly
    /// clear, which JPEG can't keep: turned upright as it is stored to
    /// show, as a portrait photo from an iPhone is stored on its side,
    /// for a player that ignores how a tag's picture is stored, and made
    /// no larger than ``largestSide``.
    public static func converted(_ source: CGImageSource) throws(Unreadable) -> Data {
        let upright: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: largestSide,
        ]
        guard
            let stored = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, upright as CFDictionary)
        else { throw Unreadable() }
        // The picture as stored says whether it is clear anywhere: the
        // turned copy's pixels have room for clearness either way.
        let format: UTType = stored.isPartlyClear ? .png : .jpeg
        let converted = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                converted, format.identifier as CFString, 1, nil)
        else { throw Unreadable() }
        CGImageDestinationAddImage(
            destination, image,
            [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Unreadable() }
        return converted as Data
    }
}

extension CGImage {
    /// Whether the picture has transparency to keep.
    fileprivate var isPartlyClear: Bool {
        switch alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly: true
        case .none, .noneSkipFirst, .noneSkipLast: false
        @unknown default: true
        }
    }
}
