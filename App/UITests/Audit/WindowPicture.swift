import CoreGraphics
import Foundation
import ImageIO

/// A picture of the audited window, in which what a frame draws is
/// measured as drawn: the color most of it shows, its ground, and the
/// marks on it, each in a color of its own, its edges blending into the
/// ground (``drawing(in:)``). The filter judges by it a text Apple's
/// audit fails (`AuditFilter.isMisjudgedText(framed:in:)`), and what the
/// app draws on a material of the system's.
struct WindowPicture {
    /// Pixels closer to the ground than this are the ground: a material's
    /// dither and the faintest edges of the glyphs.
    private static let groundLike = 1.1
    /// The most marks a frame is read as: a text, a fainter run beside it
    /// and an icon. A frame of more is a picture, a cover, say, and isn't
    /// measured.
    private static let mostMarks = 3
    /// The contrast WCAG asks of body text: a run drawn solid in a mix of
    /// a mark and the ground, fainter than this, is a mark of its own
    /// (``fainterRun(among:in:ground:mark:)``).
    private static let readable = 4.5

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

    /// What a frame draws: its ground, and the marks on it.
    struct Drawing {
        /// The color most of the frame's pixels show.
        let ground: UInt32
        /// Each mark's color, the commonest first.
        let marks: [UInt32]
        /// The columns each mark is drawn solid in, in pixels from the
        /// frame's left, in the marks' order.
        let columns: [IndexSet]

        /// The columns each mark's own color spans, in the marks' order.
        var spans: [ClosedRange<Int>] {
            columns.map { ($0.first ?? 0)...($0.last ?? 0) }
        }

        /// Each mark's contrast with the ground, in the marks' order.
        var contrasts: [Double] { marks.map { WindowPicture.contrast($0, ground) } }

        /// Which mark is an icon the frame leads with, if one is: the
        /// mark drawn first, no wider than `widest` pixels, every other
        /// mark drawn `apart` pixels or more past it, as a row's words
        /// stand apart from its icon, but for what is drawn on it, as a
        /// cover's note is.
        func leadingIcon(widest: Int, apart: Int) -> Int? {
            let spans = spans
            guard marks.count > 1,
                let first = spans.indices.min(by: { spans[$0].lowerBound < spans[$1].lowerBound })
            else { return nil }
            let icon = spans[first]
            let isOnOrPast = { (column: Int) in
                icon.contains(column) || column >= icon.upperBound + apart
            }
            let standsApart = columns.indices.allSatisfy { mark in
                mark == first || columns[mark].allSatisfy(isOnOrPast)
            }
            return standsApart && icon.count <= widest ? first : nil
        }

        /// The columns every mark but `mark` spans, together, in pixels.
        func span(besides mark: Int) -> ClosedRange<Int>? {
            let others = spans.indices.filter { $0 != mark }.map { spans[$0] }
            guard let start = others.map(\.lowerBound).min(),
                let end = others.map(\.upperBound).max()
            else { return nil }
            return start...end
        }
    }

    /// The contrasts of what a text's frame draws, its icon apart.
    struct IconAndWords {
        /// The icon's, if the frame leads with one.
        let icon: Double?
        /// Every other mark's.
        let words: [Double]
    }

    /// What `frame`, on the screen, draws: its ground, the color most of
    /// its pixels show, and the marks on it (``marks(in:on:)``). Nil when
    /// the frame isn't all in the picture, or draws more than three
    /// marks, as a cover does.
    func drawing(in frame: CGRect) -> Drawing? {
        guard let pixels = pixels(in: frame),
            let ground = Self.commonest(in: Self.counts(of: pixels.colors)),
            let marks = Self.marks(in: pixels, on: ground)
        else { return nil }
        let columns = marks.map { Self.columns(drawnSolidIn: $0, in: pixels, on: ground) }
        return Drawing(ground: ground, marks: marks, columns: columns)
    }

    /// The columns of `pixels` that `mark` is drawn solid in: its own
    /// color but where it lies beside a pixel standing further from
    /// `ground`, which makes it another mark's edge, as a white name's
    /// edges on the sidebar pass through every gray between them, a
    /// cover's gray too. Every column of its color, if it is drawn solid
    /// in none.
    private static func columns(
        drawnSolidIn mark: UInt32, in pixels: Pixels, on ground: UInt32
    ) -> IndexSet {
        let colors = pixels.colors
        let standing = { (index: Int) in contrast(colors[index], ground) }
        let own = colors.indices.filter { contrast(colors[$0], mark) < groundLike }
        let solid = own.filter { index in
            let most = standing(index) * sameStanding
            return pixels.neighbors(of: index).allSatisfy { standing($0) <= most }
        }
        return IndexSet((solid.isEmpty ? own : solid).map { $0 % pixels.width })
    }

    /// The contrast of the text framed `frame`, on the screen, as drawn:
    /// its one mark against its ground. 1 when nothing but the ground is
    /// drawn. Nil when the frame isn't all in the picture, or draws more
    /// than one mark: an icon, a cover or a badge beside a faint name,
    /// taken for its glyphs, would measure itself, and so would a
    /// readable run beside a faint one.
    func contrast(of frame: CGRect) -> Double? {
        guard let drawing = drawing(in: frame) else { return nil }
        switch drawing.contrasts.count {
        case 0: return 1
        case 1: return drawing.contrasts[0]
        default: return nil
        }
    }

    /// The contrast of the faintest mark `frame` draws: for a graphic,
    /// all of whose marks say something. 1 when nothing but the ground is
    /// drawn; nil when the frame isn't all in the picture, or draws more
    /// than three marks.
    func contrast(ofFaintestIn frame: CGRect) -> Double? {
        guard let drawing = drawing(in: frame) else { return nil }
        return drawing.contrasts.min() ?? 1
    }

    /// The contrasts of what `frame` draws as a text that holds its icon
    /// in its frame, as a sidebar row's does, with no frame of the icon's
    /// own: the icon's, the first mark, if the others are drawn two
    /// points or more past it, but for what is drawn on it, as a song's
    /// cover holds its note, and it is no wider than the frame is tall
    /// and two points, as an icon stands in a square column, and isn't
    /// the first word of `label`
    /// (``LabelWidths/isFirstWord(leading:rest:)``); and every other
    /// mark's. Nil when the frame isn't all in the picture, or
    /// draws more than three marks.
    func iconAndWords(in frame: CGRect, label: LabelWidths) -> IconAndWords? {
        guard let drawing = drawing(in: frame) else { return nil }
        let widest = Int(((frame.height + 2) * scale).rounded(.up))
        let icon = drawing.leadingIcon(widest: widest, apart: Int(2 * scale))
            .flatMap { lead -> Int? in
                guard let rest = drawing.span(besides: lead) else { return lead }
                let isWord = label.isFirstWord(
                    leading: CGFloat(drawing.spans[lead].count) / scale,
                    rest: CGFloat(rest.count) / scale)
                return isWord ? nil : lead
            }
        let contrasts = drawing.contrasts
        return IconAndWords(
            icon: icon.map { contrasts[$0] },
            words: contrasts.indices.filter { $0 != icon }.map { contrasts[$0] })
    }

    /// Whether `frame` draws marks, all of them in `color`, on a ground
    /// other than the one most of `place` shows in the window: as the
    /// system draws its selected row's label in the sidebar, white on
    /// the selection's highlight. The sidebar's outline runs past the
    /// window, so its ground is read from the part the window draws.
    func drawsOnly(_ color: UInt32, framed frame: CGRect, offTheGroundOf place: CGRect) -> Bool {
        guard let drawing = drawing(in: frame), !drawing.marks.isEmpty,
            let pixels = pixels(in: place.intersection(window)),
            let placeGround = Self.commonest(in: Self.counts(of: pixels.colors))
        else { return false }
        return Self.contrast(drawing.ground, placeGround) >= Self.groundLike
            && drawing.marks.allSatisfy { Self.contrast($0, color) < Self.groundLike }
    }

    /// What `frame` draws, in words, for a failure's report: its ground
    /// and each mark's color and contrast, or that it isn't measured.
    func reading(of frame: CGRect) -> String {
        guard let drawing = drawing(in: frame) else { return "not measured" }
        let marks = zip(drawing.marks, drawing.contrasts).map { mark, contrast in
            "\(Self.hex(mark)) at \(String(format: "%.2f", contrast)):1"
        }
        return "on \(Self.hex(drawing.ground)): "
            + (marks.isEmpty ? "nothing drawn" : marks.joined(separator: ", "))
    }

    /// `color` as #RRGGBB.
    private static func hex(_ color: UInt32) -> String {
        "#" + String(format: "%06X", color & 0xFF_FFFF)
    }

    /// How many pixels show each color of `colors`.
    private static func counts(of colors: some Sequence<UInt32>) -> [UInt32: Int] {
        colors.reduce(into: [UInt32: Int]()) { $0[$1, default: 0] += 1 }
    }

    /// The color most pixels show, by `counts`, the higher of two that
    /// tie, so a frame measures alike every time: a dictionary's order
    /// changes with each process.
    private static func commonest(in counts: [UInt32: Int]) -> UInt32? {
        counts.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key
    }

    /// The marks `pixels` draws on `ground`, the commonest first: the
    /// color most of what is drawn shows, with its mixes with the ground,
    /// its edges; then the same of what is left, until 98 in 100 of what
    /// is drawn is a mark's or its edges', the rest being where two
    /// marks' edges meet. A run drawn solid in one of a mark's mixes,
    /// which no edge is, is a mark of its own
    /// (``fainterRun(among:in:ground:mark:)``). Nil past ``mostMarks``.
    private static func marks(in pixels: Pixels, on ground: UInt32) -> [UInt32]? {
        let colors = pixels.colors
        var left = Set(colors.indices.filter { contrast(colors[$0], ground) >= groundLike })
        let drawn = left.count
        var marks: [UInt32] = []
        while left.count * 50 > drawn {
            guard marks.count < mostMarks,
                let mark = commonest(in: counts(of: left.lazy.map { colors[$0] }))
            else { return nil }
            let edges = left.filter { isMix(colors[$0], of: ground, and: mark) }
            marks.append(mark)
            if let fainter = fainterRun(among: edges, in: pixels, ground: ground, mark: mark) {
                marks.append(fainter)
            }
            left.subtract(edges)
        }
        return marks.count <= mostMarks ? marks : nil
    }

    /// The color of a run drawn solid in one of `mark`'s mixes with
    /// `ground`, among `edges`, the pixels of those mixes, if one is: a
    /// fainter text or symbol of the mark's hue beside it, under 4.5:1 on
    /// the ground, which only its being drawn solid tells from the mark's
    /// edges, as both lie on the line between the two colors. Each pixel
    /// of a glyph's edge has one beside it that stands further from the
    /// ground, of the stroke it edges, whichever mark's; a run's have
    /// none, and three or more lie together. A readable glyph's thinnest
    /// stroke at 2x, drawn between two pixels, is a run like it, but at
    /// 5:1 or more.
    private static func fainterRun(
        among edges: Set<Int>, in pixels: Pixels, ground: UInt32, mark: UInt32
    ) -> UInt32? {
        let colors = pixels.colors
        let standing = { (index: Int) in contrast(colors[index], ground) }
        let tops = edges.filter { index in
            let own = standing(index)
            guard own < readable, contrast(colors[index], mark) >= groundLike else { return false }
            return pixels.neighbors(of: index).allSatisfy { standing($0) <= own * sameStanding }
        }
        let runs = pixels.groups(of: tops).filter { $0.count >= 3 }.joined()
        return commonest(in: counts(of: runs.map { colors[$0] }))
    }

    /// How much further from the ground a pixel may stand than the one
    /// beside it and still stand alike, as a material's dither moves a
    /// solid run's pixels a level or two each way.
    private static let sameStanding = 1.03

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
    /// rows `width` pixels wide.
    private struct Pixels {
        let colors: [UInt32]
        let width: Int

        /// The indices of the pixels beside the one at `index`, across,
        /// down and corner to corner.
        func neighbors(of index: Int) -> [Int] {
            let (row, column) = index.quotientAndRemainder(dividingBy: width)
            let rows = (row - 1)...(row + 1)
            let columns = max(column - 1, 0)...min(column + 1, width - 1)
            return rows.flatMap { row in columns.map { row * width + $0 } }.filter {
                $0 != index && colors.indices.contains($0)
            }
        }

        /// `indices` in groups of pixels beside one another.
        func groups(of indices: Set<Int>) -> [[Int]] {
            var unvisited = indices
            var groups: [[Int]] = []
            while let first = unvisited.popFirst() {
                var group = [first]
                var next = 0
                while next < group.count {
                    let found = neighbors(of: group[next]).filter { unvisited.remove($0) != nil }
                    group += found
                    next += 1
                }
                groups.append(group)
            }
            return groups
        }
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
        return Pixels(colors: colors, width: right - left)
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
    fileprivate static func contrast(_ first: UInt32, _ second: UInt32) -> Double {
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
