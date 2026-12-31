import CoreGraphics
import Foundation
import ImageIO

/// A picture of the audited window, in which what a frame draws is
/// measured as drawn: the color most of it shows, with the colors like
/// it, its ground, and the marks on it, each in a color of its own, its
/// edges blending into the ground (``drawing(in:)``). The filter judges
/// by it a text Apple's audit fails (`AuditFilter.isMisjudgedText(framed:in:)`),
/// and what the app draws on a material of the system's. Where it can't
/// tell what a frame draws, it measures nothing, and the audit's verdict
/// stands.
struct WindowPicture {
    /// Pixels closer to the ground than this are the ground: a material's
    /// dither and the faintest edges of the glyphs.
    static let groundLike = 1.1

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
    /// contrast issue everywhere (found 2026-12-23). 0 where the picture
    /// isn't the whole window at a whole scale, within a pixel each way,
    /// as a window partly off its display could be pictured: every frame
    /// would be measured in another's pixels.
    var scale: Double {
        guard window.width > 0, window.height > 0 else { return 0 }
        let scale = (Double(image.width) / window.width).rounded()
        let isWhole =
            abs(Double(image.width) - window.width * scale) <= 1
            && abs(Double(image.height) - window.height * scale) <= 1
        return isWhole ? scale : 0
    }

    /// What a frame draws: its ground, and the marks on it.
    struct Drawing {
        /// The color most of the frame's pixels show, with the colors
        /// like it (``ground(of:)``).
        let ground: UInt32
        /// The ground's color and the shades it takes across the frame
        /// (``Ground/shades``).
        let shades: [UInt32]
        /// Each mark's color, the commonest first.
        let marks: [UInt32]

        /// Each mark's contrast with the ground's shade nearest it, in the
        /// marks' order: a text on a ground that shades across its frame
        /// reads only as well as where the ground comes nearest it.
        var contrasts: [Double] {
            marks.map { mark in
                shades.map { WindowPicture.contrast(mark, $0) }.min()
                    ?? WindowPicture.contrast(mark, ground)
            }
        }
    }

    /// Where a frame's marks are drawn solid, column by column and row by
    /// row: what tells a row's icon from its words.
    struct MarkPlaces {
        /// The pixels each mark is drawn solid in, in the marks' order.
        let solid: [[Int]]
        /// The frame's width, in pixels.
        let width: Int
        /// The columns each mark is drawn solid in, in pixels from the
        /// frame's left, in the marks' order.
        let columns: [IndexSet]

        /// The places of the marks drawn solid in `solid`, each mark's
        /// pixels in a frame `width` pixels wide, in the marks' order.
        init(solid: [[Int]], width: Int) {
            self.solid = solid
            self.width = width
            columns = solid.map { IndexSet($0.map { $0 % width }) }
        }

        /// The columns each mark's own color spans, in the marks' order.
        var spans: [ClosedRange<Int>] {
            columns.map { ($0.first ?? 0)...($0.last ?? 0) }
        }

        /// The mark drawn first, from the frame's left.
        var leading: Int? {
            let spans = spans
            return spans.indices.min { spans[$0].lowerBound < spans[$1].lowerBound }
        }

        /// Which mark is an icon the frame leads with, if one is: the
        /// mark drawn first, no wider than `widest` pixels, every other
        /// mark drawn `apart` pixels or more past it, as a row's words
        /// stand apart from its icon, but for what is drawn on it, as a
        /// cover's note is, and taller than those others
        /// (``standsTaller(_:)``).
        func leadingIcon(widest: Int, apart: Int) -> Int? {
            guard columns.count > 1, let first = leading else { return nil }
            let icon = spans[first]
            let isOnOrPast = { (column: Int) in
                icon.contains(column) || column >= icon.upperBound + apart
            }
            let standsApart = columns.indices.allSatisfy { mark in
                mark == first || columns[mark].allSatisfy(isOnOrPast)
            }
            return standsApart && icon.count <= widest && standsTaller(first) ? first : nil
        }

        /// Whether `icon` reaches past what the other marks draw beside
        /// it, outside its columns, above their tops and below their feet,
        /// as the sidebar sets a row's symbol larger than its letters: its
        /// icons stand 13 to 17.5 points tall, their words 9.5 to 11.5, in
        /// every window picture of the audit's runs (2026-12-31). A word's
        /// letters stand within the height of the words beside them, so a
        /// short first word, which a label naming only the rest says
        /// nothing of, isn't taken for an icon, but for one that reaches
        /// past them both ways, a capital with a descender before small
        /// letters alone, which the picture can't tell from a symbol.
        func standsTaller(_ icon: Int) -> Bool {
            let span = spans[icon]
            let iconRows = IndexSet(solid[icon].map { $0 / width })
            let besideRows = IndexSet(
                solid.indices.filter { $0 != icon }.flatMap { solid[$0] }
                    .filter { !span.contains($0 % width) }.map { $0 / width })
            guard let top = iconRows.first, let bottom = iconRows.last,
                let besideTop = besideRows.first, let besideBottom = besideRows.last
            else { return false }
            return top < besideTop && bottom > besideBottom
        }

        /// The columns every mark but `mark` spans, together, in pixels.
        func span(besides mark: Int) -> ClosedRange<Int>? {
            let others = spans.indices.filter { $0 != mark }.map { spans[$0] }
            guard let start = others.map(\.lowerBound).min(),
                let end = others.map(\.upperBound).max()
            else { return nil }
            return start...end
        }

        /// The marks but `icon` drawn solid in a column of its span: drawn
        /// on it, as a cover's note is. Any column shared counts, which is
        /// broad: where the first mark is no icon, a mark of the words
        /// sharing a column with it is held against it at 4.5:1, and a
        /// frame whose marks are alike, as two whites of a text, is kept
        /// though it reads well. That fails closed; no row the UI runs
        /// read met it (2026-12-31).
        func drawn(on icon: Int) -> [Int] {
            let span = spans[icon]
            return columns.indices.filter { mark in
                mark != icon && columns[mark].contains { span.contains($0) }
            }
        }
    }

    /// The contrasts of what a text's frame draws, its icon apart.
    struct IconAndWords {
        /// The icon's, if the frame leads with one.
        let icon: Double?
        /// Each mark's drawn on the icon, against the icon, as a cover's
        /// note is drawn on it.
        let onIcon: [Double]
        /// Every mark's but the icon's, against the ground, and, where
        /// the frame leads with no icon, each mark's drawn on the first
        /// mark, against it.
        let words: [Double]
    }

    /// What `frame`, on the screen, draws: its ground (``ground(of:)``),
    /// and the marks on it (``marks(in:on:)``), none where it draws
    /// nothing but the ground. Nil when the frame isn't all in the
    /// picture, or the picture can't tell its marks apart: more than
    /// three, as a cover draws, a mark too small to count of a color no
    /// mix of the others explains, or a faint run on a ground that
    /// shades, like the ground elsewhere in the frame but not beside it.
    func drawing(in frame: CGRect) -> Drawing? {
        measured(frame, blend: .straight)?.drawing
    }

    /// What `frame` draws (``drawing(in:)``), its edges read as `blend`
    /// takes them, and its pixels.
    private func measured(
        _ frame: CGRect, blend: EdgeBlend
    ) -> (
        drawing: Drawing, pixels: Pixels
    )? {
        guard let pixels = pixels(in: frame),
            let color = Self.ground(of: pixels.colors),
            let ground = Self.ground(in: pixels, colored: color),
            let marks = Self.marks(in: pixels, on: ground, blend: blend)
        else { return nil }
        return (Drawing(ground: color, shades: ground.shades, marks: marks), pixels)
    }

    /// The pixels of `pixels` that `mark` is drawn solid in: its own
    /// color but where it lies beside a pixel standing further from
    /// `ground`, which makes it another mark's edge, as a white name's
    /// edges on the sidebar pass through every gray between them, a
    /// cover's gray too. Every pixel of its color, if it is drawn solid
    /// in none.
    private static func pixels(
        drawnSolidIn mark: UInt32, in pixels: Pixels, on ground: UInt32
    ) -> [Int] {
        let colors = pixels.colors
        let standing = { (index: Int) in contrast(colors[index], ground) }
        let own = colors.indices.filter { contrast(colors[$0], mark) < groundLike }
        let solid = own.filter { index in
            let most = standing(index) * sameStanding
            return pixels.neighbors(of: index).allSatisfy { standing($0) <= most }
        }
        return solid.isEmpty ? own : solid
    }

    /// The contrast of the text framed `frame`, on the screen, as drawn:
    /// its one mark against its ground. Nil where the picture shows
    /// nothing to measure it by: the frame isn't all in the picture, draws
    /// nothing but the ground, or draws more than one mark, an icon, a
    /// cover or a badge beside a faint name, which taken for its glyphs
    /// would measure itself, or a readable run beside a faint one.
    func contrast(of frame: CGRect) -> Double? {
        guard let contrasts = drawing(in: frame)?.contrasts, contrasts.count == 1 else {
            return nil
        }
        return contrasts[0]
    }

    /// The contrast of the faintest mark `frame` draws: for a graphic,
    /// all of whose marks say something. Nil when the frame isn't all in
    /// the picture, draws nothing but the ground, or draws more than
    /// three marks.
    func contrast(ofFaintestIn frame: CGRect) -> Double? {
        drawing(in: frame)?.contrasts.min()
    }

    /// The contrasts of what `frame` draws as a text that holds its icon
    /// in its frame, as a sidebar row's does, with no frame of the icon's
    /// own: the icon's, the first mark, if the others are drawn two
    /// points or more past it, but for what is drawn on it, as a song's
    /// cover holds its note, it is no wider than the frame is tall and
    /// two points, as an icon stands in a square column, it stands taller
    /// than the others, above and below (``MarkPlaces/standsTaller(_:)``),
    /// and the rest holds the whole of `label`, so the first mark is no
    /// word of it (``LabelWidths/isAllDrawn(within:)``); each mark's
    /// drawn on the icon, against the icon; and every other mark's.
    /// Where the first mark isn't the icon, what is drawn on it is
    /// measured against it among the words: a note on a cover the
    /// picture can't show is an icon, drawn no taller than the name or
    /// before words not known, is held to the text's reading of it, not
    /// to the sidebar's ground it doesn't stand on. Nil when the frame
    /// isn't all in the picture, or the picture can't tell its marks
    /// apart (``drawing(in:)``).
    func iconAndWords(in frame: CGRect, label: LabelWidths) -> IconAndWords? {
        guard let measured = measured(frame, blend: .straight) else { return nil }
        let (drawing, pixels) = measured
        let marks = MarkPlaces(
            solid: drawing.marks.map {
                Self.pixels(drawnSolidIn: $0, in: pixels, on: drawing.ground)
            },
            width: pixels.width)
        let widest = Int(((frame.height + 2) * scale).rounded(.up))
        let icon = marks.leadingIcon(widest: widest, apart: Int(2 * scale))
            .flatMap { lead -> Int? in
                guard let rest = marks.span(besides: lead),
                    label.isAllDrawn(within: CGFloat(rest.count) / scale)
                else { return nil }
                return lead
            }
        let contrasts = drawing.contrasts
        let drawnOn = { (first: Int) in
            marks.drawn(on: first).map { Self.contrast(drawing.marks[$0], drawing.marks[first]) }
        }
        guard let icon else {
            return IconAndWords(
                icon: nil, onIcon: [], words: contrasts + (marks.leading.map(drawnOn) ?? []))
        }
        return IconAndWords(
            icon: contrasts[icon], onIcon: drawnOn(icon),
            words: contrasts.indices.filter { $0 != icon }.map { contrasts[$0] })
    }

    /// Whether `frame` draws marks, all of them in `color`, on a ground
    /// other than `place`'s in the window: as the system draws its
    /// selected row's label in the sidebar, white on the selection's
    /// highlight, its edges read as `edges` gives. The sidebar's outline
    /// runs past the window, so its ground is read from the part the
    /// window draws.
    func drawsOnly(
        _ color: UInt32, framed frame: CGRect, offTheGroundOf place: CGRect, edges: EdgeBlend
    ) -> Bool {
        guard let drawing = measured(frame, blend: edges)?.drawing, !drawing.marks.isEmpty,
            let pixels = pixels(in: place.intersection(window)),
            let placeGround = Self.ground(of: pixels.colors)
        else { return false }
        return Self.contrast(drawing.ground, placeGround) >= Self.groundLike
            && drawing.marks.allSatisfy { Self.contrast($0, color) < Self.groundLike }
    }

    /// What `frame` draws, in words, for a failure's report: its ground
    /// and each mark's color and contrast, or that it isn't measured, its
    /// edges read as `edges` gives, straight unless given.
    func reading(of frame: CGRect, edges: EdgeBlend = .straight) -> String {
        guard let drawing = measured(frame, blend: edges)?.drawing else { return "not measured" }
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

    /// The pixels `frame`, on the screen, covers, or nil when it runs past
    /// the picture, or is of no place, null or endless, as an element's
    /// frame can be. Only those pixels are converted, as converting the
    /// whole picture took a quarter of a second.
    private func pixels(in frame: CGRect) -> Pixels? {
        guard !frame.isNull, !frame.isInfinite,
            [frame.minX, frame.minY, frame.maxX, frame.maxY].allSatisfy(\.isFinite)
        else { return nil }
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
    static func contrast(_ first: UInt32, _ second: UInt32) -> Double {
        let (lighter, darker) = (
            max(luminance(first), luminance(second)), min(luminance(first), luminance(second))
        )
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// WCAG's relative luminance of an sRGB color.
    static func luminance(_ color: UInt32) -> Double {
        func linear(_ channel: UInt32) -> Double {
            let value = Double(channel & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color >> 16) + 0.7152 * linear(color >> 8) + 0.0722 * linear(color)
    }
}
