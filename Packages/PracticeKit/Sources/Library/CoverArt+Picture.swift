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

    /// The most pixels a picture chosen may have, past a 100-megapixel
    /// camera's photo: one with more is refused before it is read, as
    /// reading it whole to make its cover would take gigabytes.
    static let mostPixels = 120_000_000

    /// `picture`, a picture a person chose, as a song's cover
    /// (``cover(from:original:)``). Throws ``Unreadable`` when it isn't
    /// a picture ImageIO reads whole.
    public static func cover(from picture: Data) throws(Unreadable) -> Data {
        guard let source = CGImageSourceCreateWithData(picture as CFData, nil) else {
            throw Unreadable()
        }
        return try cover(from: source) { picture }
    }

    /// The picture at `file`, a person chose, as a song's cover
    /// (``cover(from:original:)``), read from its disk only as far as
    /// that needs. Throws ``Unreadable`` when it isn't a picture ImageIO
    /// reads whole, or can't be read.
    public static func cover(at file: URL) throws(Unreadable) -> Data {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else {
            throw Unreadable()
        }
        return try cover(from: source) { try Data(contentsOf: file) }
    }

    /// The picture `source` reads as a song's cover: its `original`
    /// bytes where it is a JPEG or PNG, square, upright, no larger than
    /// ``largestSide`` and saying nothing beside its pixels; otherwise
    /// its middle square made so (``square(_:width:height:)``). Refused
    /// past ``mostPixels``, unread.
    private static func cover(
        from source: CGImageSource, original: () throws -> Data
    ) throws(Unreadable) -> Data {
        guard CGImageSourceGetStatus(source) == .statusComplete,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int,
            width > 0, height > 0, Double(width) * Double(height) <= Double(mostPixels)
        else { throw Unreadable() }
        let isUpright = (properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1
        if let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
            type.conforms(to: .jpeg) || type.conforms(to: .png),
            isUpright, width == height, width <= largestSide, saysNothingButItsPixels(source)
        {
            do {
                return try original()
            } catch {
                throw Unreadable()
            }
        }
        return try square(source, width: width, height: height)
    }

    /// The middle square of the picture `source` reads, stored `width`
    /// by `height`: turned upright, no larger than ``largestSide``, as
    /// ``encoded(_:partlyClear:)`` keeps it. Square, as the app shows a
    /// cover, so a player that fits a cover rather than fill its square
    /// shows the same.
    private static func square(
        _ source: CGImageSource, width: Int, height: Int
    ) throws(Unreadable) -> Data {
        let longer = max(width, height)
        let shorter = min(width, height)
        let longest = min(longer, (largestSide * longer + shorter - 1) / shorter)
        let upright: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longest,
        ]
        guard
            let stored = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, upright as CFDictionary)
        else { throw Unreadable() }
        let side = min(image.width, image.height, largestSide)
        let middle = CGRect(
            x: (image.width - side) / 2, y: (image.height - side) / 2, width: side, height: side)
        guard let square = image.cropping(to: middle) else { throw Unreadable() }
        return try encoded(square, partlyClear: stored.isPartlyClear)
    }

    /// Whether the picture `source` reads says nothing beside how its
    /// pixels are stored: no place, time, camera or author, which a
    /// photo carries and every mix would carry on to whoever it is
    /// shared with.
    private static func saysNothingButItsPixels(_ source: CGImageSource) -> Bool {
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else { return true }
        let tags = CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag] ?? []
        return tags.allSatisfy { tag in
            CGImageMetadataTagCopyPrefix(tag) as String? == "exif"
                && pixelTags.contains(CGImageMetadataTagCopyName(tag) as String? ?? "")
        }
    }

    /// The EXIF tags ImageIO writes of every picture it saves, saying
    /// only how its pixels are stored.
    private static let pixelTags: Set = ["ColorSpace", "PixelXDimension", "PixelYDimension"]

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
        return try encoded(image, partlyClear: stored.isPartlyClear)
    }

    /// `image` as JPEG, or as PNG where `partlyClear`, which JPEG can't
    /// keep, with nothing said beside its pixels. The picture as stored
    /// says whether it is clear anywhere: a turned copy's pixels have
    /// room for clearness either way.
    private static func encoded(_ image: CGImage, partlyClear: Bool) throws(Unreadable) -> Data {
        let format: UTType = partlyClear ? .png : .jpeg
        let encoded = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                encoded, format.identifier as CFString, 1, nil)
        else { throw Unreadable() }
        CGImageDestinationAddImage(
            destination, image,
            [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Unreadable() }
        return encoded as Data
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
