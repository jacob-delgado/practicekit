import CoreGraphics
import Foundation
import ImageIO

/// A picture of the audited window, in which a text Apple's audit
/// misjudges is measured instead.
///
/// The audit fails a text whose frame's top is off a whole point down the
/// screen, and passes it on one, though its pixels are the same: the
/// Journal calendar's caption in some forty placings (2026-12-26), and a
/// step's countdown, at body size, in eighteen audits (2026-12-27): at
/// 332.5 and 333.5 it failed every time, at 333.0 it passed every time,
/// its glyphs #DFDFDF on #2B2C2E, 10.5:1, a pixel lower each time. Where
/// its frame stood across the screen made no difference. So such a text
/// is judged by how it is drawn: the color most of its frame shows, its
/// ground, against the color most of its glyphs show. A text too faint
/// to read measures faint here too, so nothing the audit fails for good
/// reason is left out.
struct WindowPicture {
    /// The contrast WCAG asks of body text, asked of every text here.
    static let readable = 4.5
    /// Pixels closer to the ground than this are the ground: a material's
    /// dither and the faintest edges of the glyphs.
    private static let groundLike = 1.1

    /// The window's frame, in XCTest's points.
    let window: CGRect
    /// Pixels per point.
    let scale: Double
    private let width: Int
    private let height: Int
    /// Each pixel's color, 0xRRGGBB in sRGB, row by row from the top.
    private let colors: [UInt32]

    /// A picture `width` pixels wide of `colors`, row by row from the top.
    init(colors: [UInt32], width: Int, window: CGRect, scale: Double) {
        self.colors = colors
        self.width = width
        height = width > 0 ? colors.count / width : 0
        self.window = window
        self.scale = scale
    }

    /// The window's picture as XCTest takes it, read in sRGB; nil when it
    /// can't be read.
    init?(png: Data, window: CGRect, scale: Double) {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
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
        let colors = stride(from: 0, to: bytes.count, by: 4).map { index in
            UInt32(bytes[index]) << 16 | UInt32(bytes[index + 1]) << 8 | UInt32(bytes[index + 2])
        }
        self.init(colors: colors, width: width, window: window, scale: scale)
    }

    /// Whether the audit misjudges a text framed `frame`: its top off a
    /// whole point.
    static func misjudges(_ frame: CGRect) -> Bool {
        frame.minY != frame.minY.rounded()
    }

    /// Whether the text framed `frame`, on the screen, is one the audit
    /// misjudges, and reads at 4.5:1 or more as drawn. No for a text on
    /// whole points, or outside the picture: the audit's verdict stands.
    func readsWell(_ frame: CGRect) -> Bool {
        guard Self.misjudges(frame), let contrast = contrast(of: frame) else { return false }
        return contrast >= Self.readable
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
    /// when it runs past the picture.
    private func pixels(in frame: CGRect) -> [UInt32]? {
        let left = Int(((frame.minX - window.minX) * scale).rounded(.down))
        let top = Int(((frame.minY - window.minY) * scale).rounded(.down))
        let right = Int(((frame.maxX - window.minX) * scale).rounded(.up))
        let bottom = Int(((frame.maxY - window.minY) * scale).rounded(.up))
        guard left >= 0, top >= 0, right <= width, bottom <= height, left < right, top < bottom
        else { return nil }
        return (top..<bottom).flatMap { row in
            colors[(row * width + left)..<(row * width + right)]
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
