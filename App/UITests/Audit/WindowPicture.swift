import CoreGraphics
import Foundation
import ImageIO

/// A picture of the audited window, in which a text's contrast is
/// measured as drawn: the color most of its frame shows, its ground,
/// against the color most of its glyphs show. The filter judges by it a
/// text Apple's audit misjudges (`AuditFilter.misjudges(_:)`).
struct WindowPicture {
    /// Pixels closer to the ground than this are the ground: a material's
    /// dither and the faintest edges of the glyphs.
    private static let groundLike = 1.1

    /// The window's frame, in XCTest's points.
    let window: CGRect
    /// The picture as taken, decoded as a frame is first measured, and
    /// then kept decoded: ImageIO caches what it decodes.
    private let image: CGImage

    /// A picture of `window` as `image` draws it.
    init(image: CGImage, window: CGRect) {
        self.image = image
        self.window = window
    }

    /// The window's picture as XCTest takes it; nil when it can't be read.
    /// Nothing is decoded here: a picture is about six million pixels at
    /// 2x, and most audits measure no frame in it.
    init?(png: Data, window: CGRect) {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        self.init(image: image, window: window)
    }

    /// Pixels per point where the window is drawn, 1 on CI's runner and 2
    /// on Retina: the picture's pixels against the points of the window's
    /// frame. Not the size of XCTest's image of it, which macOS 27.3 gives
    /// in pixels too: that read 1 on Retina, and the filter dropped every
    /// contrast issue everywhere (found 2026-12-23).
    var scale: Double {
        window.width > 0 ? (Double(image.width) / window.width).rounded() : 0
    }

    /// The contrast of the text framed `frame`, on the screen, as drawn:
    /// its ground, the color most of its pixels show, against the color
    /// most of the rest show. 1 when nothing but the ground is drawn; nil
    /// when the frame isn't all in the picture.
    func contrast(of frame: CGRect) -> Double? {
        guard let pixels = pixels(in: frame) else { return nil }
        var counts: [UInt32: Int] = [:]
        for color in pixels { counts[color, default: 0] += 1 }
        guard let ground = counts.max(by: { $0.value < $1.value })?.key else { return nil }
        let glyphs = counts.filter { Self.contrast($0.key, ground) >= Self.groundLike }
        guard let glyph = glyphs.max(by: { $0.value < $1.value })?.key else { return 1 }
        return Self.contrast(glyph, ground)
    }

    /// The colors of the pixels `frame`, on the screen, covers, or nil
    /// when it runs past the picture. Only those pixels are converted, as
    /// converting the whole picture took a quarter of a second.
    private func pixels(in frame: CGRect) -> [UInt32]? {
        let scale = scale
        let left = Int(((frame.minX - window.minX) * scale).rounded(.down))
        let top = Int(((frame.minY - window.minY) * scale).rounded(.down))
        let right = Int(((frame.maxX - window.minX) * scale).rounded(.up))
        let bottom = Int(((frame.maxY - window.minY) * scale).rounded(.up))
        guard left >= 0, top >= 0, right <= image.width, bottom <= image.height,
            left < right, top < bottom,
            let pixels = image.cropping(
                to: CGRect(x: left, y: top, width: right - left, height: bottom - top))
        else { return nil }
        return Self.colors(of: pixels)
    }

    /// Each pixel's color in `image`, 0xRRGGBB in sRGB, row by row from
    /// the top; nil when it can't be drawn.
    private static func colors(of image: CGImage) -> [UInt32]? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let (width, height) = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        return stride(from: 0, to: bytes.count, by: 4).map { index in
            UInt32(bytes[index]) << 16 | UInt32(bytes[index + 1]) << 8 | UInt32(bytes[index + 2])
        }
    }

    /// WCAG's contrast ratio of two sRGB colors.
    private static func contrast(_ first: UInt32, _ second: UInt32) -> Double {
        let (lighter, darker) = (
            max(luminance(first), luminance(second)), min(luminance(first), luminance(second))
        )
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// WCAG's relative luminance of an sRGB color.
    private static func luminance(_ color: UInt32) -> Double {
        func linear(_ channel: UInt32) -> Double {
            let value = Double(channel & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color >> 16) + 0.7152 * linear(color >> 8) + 0.0722 * linear(color)
    }
}
