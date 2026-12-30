import CoreGraphics
import Foundation
import ImageIO

/// A picture of the audited window, in which a text's contrast is
/// measured as drawn: the color most of its frame shows, its ground,
/// against the color most of its glyphs show, when nothing else is drawn
/// there. The filter judges by it a text Apple's audit misjudges
/// (`AuditFilter.misjudges(_:)`).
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
    /// its ground, the color most of its pixels show, against its glyphs',
    /// the color most of the rest show. 1 when nothing but the ground is
    /// drawn. Nil when the frame isn't all in the picture, or holds more
    /// than one text's colors (``isOneText(_:ground:glyph:)``): an icon, a
    /// cover or a badge beside a faint name, taken for its glyphs, would
    /// measure itself.
    func contrast(of frame: CGRect) -> Double? {
        guard let pixels = pixels(in: frame) else { return nil }
        let counts = Self.counts(of: pixels.colors)
        guard let ground = Self.commonest(in: counts) else { return nil }
        let drawn = counts.filter { Self.contrast($0.key, ground) >= Self.groundLike }
        guard let glyph = Self.commonest(in: drawn) else { return 1 }
        guard Self.isOneText(drawn, ground: ground, glyph: glyph) else { return nil }
        return Self.contrast(glyph, ground)
    }

    /// The narrowest gap in what's drawn, in points, taken for the one
    /// between a row's icon and its words: the sidebar's rows leave 6.5
    /// to 10.5 points (2026-12-30), where their letters stand at most a
    /// point and a half apart.
    private static let iconGap = 5.0

    /// The contrast of the words framed `frame` past the icon or cover
    /// before them, as a sidebar row's text holds its icon in its frame:
    /// ``contrast(of:)`` of the frame from the end of its first gap in
    /// what's drawn, ``iconGap`` points or wider, after what is drawn
    /// first. Nil where no such gap is.
    func contrast(ofWordsAfterIconIn frame: CGRect) -> Double? {
        guard let words = wordsAfterIcon(in: frame) else { return nil }
        return contrast(of: words)
    }

    /// The part of `frame` past its first run of columns ``iconGap``
    /// points or wider that show only the ground, after one that shows
    /// more; nil where there is none.
    private func wordsAfterIcon(in frame: CGRect) -> CGRect? {
        guard let pixels = pixels(in: frame),
            let ground = Self.commonest(in: Self.counts(of: pixels.colors))
        else { return nil }
        let (colors, width) = (pixels.colors, pixels.width)
        let height = colors.count / width
        let showsGround = (0..<width).map { column in
            (0..<height).allSatisfy { row in
                Self.contrast(colors[row * width + column], ground) < Self.groundLike
            }
        }
        guard let first = showsGround.firstIndex(of: false) else { return nil }
        let gap = Int((Self.iconGap * scale).rounded(.up))
        var run = 0
        for column in first..<width {
            if showsGround[column] {
                run += 1
            } else if run >= gap {
                let start = window.minX + Double(pixels.left + column) / scale
                return CGRect(
                    x: start, y: frame.minY, width: frame.maxX - start, height: frame.height)
            } else {
                run = 0
            }
        }
        return nil
    }

    /// How many pixels show each color of `colors`.
    private static func counts(of colors: [UInt32]) -> [UInt32: Int] {
        colors.reduce(into: [UInt32: Int]()) { $0[$1, default: 0] += 1 }
    }

    /// The color most pixels show, by `counts`, the higher of two that
    /// tie, so a frame measures alike every time: a dictionary's order
    /// changes with each process.
    private static func commonest(in counts: [UInt32: Int]) -> UInt32? {
        counts.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key
    }

    /// Whether the colors `drawn`, with how many pixels show each, are one
    /// text's, in `glyph` on `ground`: nearly all of them, 98 in 100, the
    /// glyph's color or a mix of it with the ground, as a glyph's edges
    /// blend into it; and none of the mixes drawn solid, as a fainter text
    /// beside a darker square of the same hue would be, every pixel of it
    /// a mix by its color. A glyph's edges cover pixels by every share, so
    /// its mixes spread over many colors: the commonest held 10 of the
    /// step's countdown's 250, and none here may hold a quarter of them.
    private static func isOneText(_ drawn: [UInt32: Int], ground: UInt32, glyph: UInt32) -> Bool {
        let mixes = drawn.filter { isMix($0.key, of: ground, and: glyph) }
        guard mixes.values.reduce(0, +) * 100 >= drawn.values.reduce(0, +) * 98 else {
            return false
        }
        let edges = mixes.filter { contrast($0.key, glyph) >= groundLike }.values
        return (edges.max() ?? 0) * 4 <= edges.reduce(0, +)
    }

    /// How far, in sRGB levels, a mix of two colors may lie from the line
    /// between them: a dither moves a pixel a level or two each way, and
    /// the glyphs' edges measured lay within two and a half of it.
    private static let mixTolerance = 6.0

    /// Whether `color` is a mix of `ground` and `glyph`: on the line
    /// between them, in sRGB levels, within ``mixTolerance``.
    private static func isMix(_ color: UInt32, of ground: UInt32, and glyph: UInt32) -> Bool {
        let (point, start, end) = (levels(color), levels(ground), levels(glyph))
        let along = zip(end, start).map(-)
        let toPoint = zip(point, start).map(-)
        let length = along.map { $0 * $0 }.reduce(0, +)
        let share =
            length > 0 ? min(max(zip(toPoint, along).map(*).reduce(0, +) / length, 0), 1) : 0
        let away = zip(toPoint, along).map { $0 - share * $1 }
        return away.map { $0 * $0 }.reduce(0, +) <= mixTolerance * mixTolerance
    }

    /// The red, green and blue levels of an sRGB color, 0 to 255.
    private static func levels(_ color: UInt32) -> [Double] {
        [color >> 16, color >> 8, color].map { Double($0 & 0xFF) }
    }

    /// The pixels of a frame: their colors, row by row from the top, the
    /// rows `width` pixels wide, from the picture's column `left`.
    private struct Pixels {
        let colors: [UInt32]
        let left: Int
        let width: Int
    }

    /// The pixels `frame`, on the screen, covers, or nil when it runs past
    /// the picture. Only those pixels are converted, as converting the
    /// whole picture took a quarter of a second.
    private func pixels(in frame: CGRect) -> Pixels? {
        let scale = scale
        let left = Int(((frame.minX - window.minX) * scale).rounded(.down))
        let top = Int(((frame.minY - window.minY) * scale).rounded(.down))
        let right = Int(((frame.maxX - window.minX) * scale).rounded(.up))
        let bottom = Int(((frame.maxY - window.minY) * scale).rounded(.up))
        guard left >= 0, top >= 0, right <= image.width, bottom <= image.height,
            left < right, top < bottom,
            let pixels = image.cropping(
                to: CGRect(x: left, y: top, width: right - left, height: bottom - top)),
            let colors = Self.colors(of: pixels)
        else { return nil }
        return Pixels(colors: colors, left: left, width: right - left)
    }

    /// Each pixel's color in `image`, 0xRRGGBB in sRGB, row by row from
    /// the top; nil when it can't be drawn. A test reads a picture by it
    /// too, where only pixels show what changed (a song's artwork in its
    /// row, `SongMenuUITests`).
    static func colors(of image: CGImage) -> [UInt32]? {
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
