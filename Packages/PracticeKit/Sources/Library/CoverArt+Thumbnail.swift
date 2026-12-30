import CoreGraphics
import Foundation
import ImageIO

extension CoverArt {
    /// A cover that couldn't be read as an image: gone since the library
    /// was read, or not an image at all.
    public struct Unreadable: Error {}

    /// The cover at `url`, decoded no larger than `pixels` on its longer
    /// side, away from the caller's actor: a sidebar row draws an 18-point
    /// cover, and decoding a scan thousands of pixels across for it costs
    /// time and memory the window shouldn't spend. Refused unread past
    /// ``mostPixels``, as a cover kept as it came may be.
    @concurrent
    public static func thumbnail(of url: URL, fitting pixels: Int) async throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, pixels),
        ]
        guard
            let source = CGImageSourceCreateWithURL(
                url as CFURL,
                [
                    kCGImageSourceShouldCache: false,
                    kCGImageSourceAllowableTypes: songFilePictures,
                ] as CFDictionary)
        else { throw Unreadable() }
        _ = try readable(source)
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw Unreadable() }
        return image
    }
}
