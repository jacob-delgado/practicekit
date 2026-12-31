import Foundation

/// How a frame's pixels read as the marks drawn on its ground: which
/// colors are a mark's or its edges', and which a fainter run's.
extension WindowPicture {
    /// The most marks a frame is read as: a text, a fainter run beside it
    /// and an icon. A frame of more is a picture, a cover, say, and isn't
    /// measured.
    private static let mostMarks = 3
    /// The contrast WCAG asks of body text: a run drawn solid in a mix of
    /// a mark and the ground, fainter than this, is a mark of its own
    /// (``fainterRun(among:in:ground:mark:)``).
    private static let readable = 4.5

    /// How many pixels show each color of `colors`.
    static func counts(of colors: some Sequence<UInt32>) -> [UInt32: Int] {
        colors.reduce(into: [UInt32: Int]()) { $0[$1, default: 0] += 1 }
    }

    /// The color most pixels show, by `counts`, the higher of two that
    /// tie, so a frame measures alike every time: a dictionary's order
    /// changes with each process.
    static func commonest(in counts: [UInt32: Int]) -> UInt32? {
        counts.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key
    }

    /// The marks `pixels` draws on `ground`, the commonest first: the
    /// color most of what is drawn shows, with its mixes with the ground,
    /// its edges; then the same of what is left, until 98 in 100 of what
    /// is drawn is a mark's or its edges', the rest being where two
    /// marks' edges meet. A run drawn solid in one of a mark's mixes,
    /// which no edge is, is a mark of its own
    /// (``fainterRun(among:in:ground:mark:)``). None where nothing but the
    /// ground is drawn. Nil past ``mostMarks``.
    static func marks(in pixels: Pixels, on ground: UInt32) -> [UInt32]? {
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
    static let sameStanding = 1.03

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
    struct Pixels {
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
}
