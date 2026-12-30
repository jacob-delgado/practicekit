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

    /// The most pixels a cover may be read from, past a 100-megapixel
    /// camera's photo: a picture chosen, a song file's artwork, one found
    /// online, or a cover a library kept. One with more is refused before
    /// it is read (``readable(_:)``), as reading it whole would take
    /// gigabytes.
    static let mostPixels = 120_000_000

    /// The longest a picture chosen is read at, eight covers side by
    /// side: a panorama read at a cover's height, 60,000 by 2,000 pixels
    /// read 42,000 long, would take hundreds of megabytes for the middle
    /// square kept, so one longer makes a cover smaller than
    /// ``largestSide``.
    static let longestRead = 8 * largestSide

    /// The kinds of picture a cover is read as from a song file's
    /// artwork, a picture found online, or a cover a library keeps: those
    /// song files and Apple carry, and a library saves. ImageIO reads
    /// dozens more (camera raw, OpenEXR, icons), each a decoder more that
    /// bytes no one chose could reach.
    static let songFilePictures = [UTType.jpeg, .png, .heic, .tiff, .gif, .bmp].map(\.identifier)

    /// The picture `data` holds, read only as one of
    /// ``songFilePictures``; nil when ImageIO can't begin to.
    static func songFilePicture(_ data: Data) -> CGImageSource? {
        CGImageSourceCreateWithData(
            data as CFData,
            [kCGImageSourceAllowableTypes: songFilePictures] as CFDictionary)
    }

    /// `artwork`, a song file's or one found online, as a song's cover
    /// (``cover(of:)``), read only as a kind of picture those carry
    /// (``songFilePictures``). Throws ``Unreadable`` when it isn't one
    /// ImageIO reads whole.
    public static func cover(from artwork: Data) throws(Unreadable) -> Data {
        guard let source = songFilePicture(artwork) else { throw Unreadable() }
        return try cover(of: source)
    }

    /// The picture at `file`, a person chose, as a song's cover
    /// (``cover(of:)``), read from its disk only as far as that needs.
    /// Throws ``Unreadable`` when it isn't a picture ImageIO reads whole,
    /// or can't be read.
    public static func cover(at file: URL) throws(Unreadable) -> Data {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else {
            throw Unreadable()
        }
        return try cover(of: source)
    }

    /// The picture `source` reads as a song's cover: its middle square,
    /// made again (``square(_:width:height:)``), never its own bytes,
    /// whatever its tags say. A file carries more than ImageIO reads as
    /// tags (a JPEG's comments, a PNG's text, bytes after the picture),
    /// and every mix would carry it to whoever the mix is shared with.
    /// Refused past ``mostPixels``, unread.
    private static func cover(of source: CGImageSource) throws(Unreadable) -> Data {
        let stored = try readable(source)
        return try square(source, width: stored.width, height: stored.height)
    }

    /// The size the picture `source` holds is stored at, read from its
    /// header alone, before any cover is read from it. Throws
    /// ``Unreadable`` when ImageIO doesn't have it whole, or it has more
    /// than ``mostPixels``: a picture made to exhaust memory as it's
    /// read is a few kilobytes on the disk.
    static func readable(
        _ source: CGImageSource
    ) throws(Unreadable) -> (
        width: Int, height: Int
    ) {
        guard CGImageSourceGetStatus(source) == .statusComplete,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int,
            width > 0, height > 0, Double(width) * Double(height) <= Double(mostPixels)
        else { throw Unreadable() }
        return (width, height)
    }

    /// The middle square of the picture `source` reads, stored `width`
    /// by `height`, read no longer than ``longestRead``: turned upright,
    /// no larger than ``largestSide``, as ``encoded(_:partlyClear:)``
    /// keeps it. Square, as the app shows a cover, so a player that fits
    /// a cover rather than fill its square shows the same.
    private static func square(
        _ source: CGImageSource, width: Int, height: Int
    ) throws(Unreadable) -> Data {
        let longer = max(width, height)
        let shorter = min(width, height)
        let longest = min(longer, (largestSide * longer + shorter - 1) / shorter, longestRead)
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

    /// `cover`, a song's cover as its folder keeps it, made again from its
    /// picture for a mix's tags: as JPEG, or as PNG where it is partly
    /// clear, which JPEG can't keep; turned upright as it is stored to
    /// show, as a portrait photo from an iPhone is stored on its side,
    /// for a player that ignores how a tag's picture is stored; and made
    /// no larger than ``largestSide``. Throws ``Unreadable`` when it
    /// isn't a picture ImageIO reads whole, or has more than
    /// ``mostPixels``, as a cover a library kept as it came may.
    public static func converted(_ cover: Data) throws(Unreadable) -> Data {
        guard let source = songFilePicture(cover) else { throw Unreadable() }
        _ = try readable(source)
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
            destination, try inSRGB(image, partlyClear: partlyClear),
            [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Unreadable() }
        return encoded as Data
    }
}

extension CoverArt {
    /// `image` drawn again in sRGB: its colors as they show, in the
    /// profile every player knows. A picture is saved with its color
    /// profile, whose own tags (a description, private ones) can carry
    /// text as a comment does, and sRGB's carry only sRGB's.
    fileprivate static func inSRGB(
        _ image: CGImage, partlyClear: Bool
    ) throws(Unreadable) -> CGImage {
        let alpha: CGImageAlphaInfo = partlyClear ? .premultipliedLast : .noneSkipLast
        guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: sRGB, bitmapInfo: alpha.rawValue)
        else { throw Unreadable() }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let drawn = context.makeImage() else { throw Unreadable() }
        return drawn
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
