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
    /// time and memory the window shouldn't spend.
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
                url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw Unreadable() }
        return image
    }
}
