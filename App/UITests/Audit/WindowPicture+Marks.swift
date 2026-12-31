import Foundation

/// How a frame's pixels read as its ground and the marks drawn on it:
/// which colors are the ground, which are a mark's or its edges', and
/// what no mark explains, where the picture measures nothing.
extension WindowPicture {
    /// The most marks a frame is read as: a text, a fainter run beside it
    /// and an icon. A frame of more is a picture, a cover, say, and isn't
    /// measured.
    private static let mostMarks = 3
    /// The contrast WCAG asks of body text: a run drawn solid in a mix of
    /// a mark and the ground, fainter than this, is a mark of its own
    /// (``fainterRuns(among:in:on:mark:)``).
    private static let readable = 4.5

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

    /// How many of the colors most pixels show may be a frame's ground: a
    /// material dithers its ground over a few.
    private static let groundCandidates = 8

    /// The ground of a frame whose pixels show `colors`: of the colors
    /// most pixels show, the one with the most pixels like it, within
    /// ``groundLike``, as a material dithers its ground over colors a
    /// level apart, each of which heavy figures can outnumber; then the
    /// commonest, then the higher (``commonest(in:)``).
    static func ground(of colors: [UInt32]) -> UInt32? {
        let counts = counts(of: colors)
        let candidates = counts.sorted { ($0.value, $0.key) > ($1.value, $1.key) }
            .prefix(groundCandidates)
        let alike = { (color: UInt32) in
            counts.reduce(0) { $0 + (contrast($1.key, color) < groundLike ? $1.value : 0) }
        }
        return candidates.map { (color: $0.key, count: $0.value, alike: alike($0.key)) }
            .max { ($0.alike, $0.count, $0.color) < ($1.alike, $1.count, $1.color) }?.color
    }

    /// A frame's ground as drawn: its color, which of the frame's pixels
    /// are its, and the shades it takes across the frame.
    struct Ground {
        /// The color most of the frame's pixels show, with the colors
        /// like it (``ground(of:)``).
        let color: UInt32
        /// Whether each of the frame's pixels is the ground's.
        let pixels: [Bool]
        /// The ground's color, and the darkest and the lightest shades it
        /// takes where it shades across the frame past its color's
        /// dither, as a glass popover is lighter at its top than a line of
        /// text further down.
        let shades: [UInt32]
    }

    /// The ground of `pixels`, whose color is `color`: the pixels within
    /// ``groundLike`` of it, and those reached from them through pixels
    /// that each lie within ``shadeStep`` of every pixel beside them, as a
    /// material shades across a frame (``Pixels/smoothness()``). An
    /// edge steps across from the ground to what is drawn, a glyph's, a
    /// chip's corner, or a faint mark's whose edge slants a level a pixel
    /// along it, so no step enters a mark. Its shades are the darkest and
    /// the lightest so reached; a pixel within them that nothing reaches,
    /// as the ground inside a glyph's counter, is the ground's as well.
    /// Nil where such a ground holds a run unlike the ground nearest it
    /// (``holdsARunUnlikeTheGround(_:in:smooth:)``), which the picture
    /// can't tell from the ground.
    static func ground(in pixels: Pixels, colored color: UInt32) -> Ground? {
        let colors = pixels.colors
        let standing = colors.map { luminance($0) + 0.05 }
        let groundStanding = luminance(color) + 0.05
        let ratio = { (first: Double, second: Double) in max(first, second) / min(first, second) }
        let isSmooth = pixels.smoothness()
        var isGround = standing.map { ratio($0, groundStanding) < groundLike }
        let besideTheRest = pixels.within(1, of: isGround.map { !$0 })
        var reached = isGround.indices.filter { isGround[$0] && besideTheRest[$0] }
        var shaded: [Int] = []
        while let index = reached.popLast() {
            for neighbor in pixels.neighbors(of: index)
            where !isGround[neighbor] && isSmooth[neighbor] {
                isGround[neighbor] = true
                reached.append(neighbor)
                shaded.append(neighbor)
            }
        }
        guard let darkest = shaded.min(by: { standing[$0] < standing[$1] }),
            let lightest = shaded.max(by: { standing[$0] < standing[$1] })
        else { return Ground(color: color, pixels: isGround, shades: [color]) }
        let within =
            min(standing[darkest], groundStanding)...max(standing[lightest], groundStanding)
        let isTheGrounds = isGround.indices.map { isGround[$0] || within.contains(standing[$0]) }
        guard !holdsARunUnlikeTheGround(isTheGrounds, in: pixels, smooth: isSmooth) else {
            return nil
        }
        return Ground(
            color: color, pixels: isTheGrounds, shades: [color, colors[darkest], colors[lightest]])
    }

    /// How far, in pixels, the ground nearest a pixel is looked for
    /// around it: four points at 2x.
    private static let nearestReach = 8

    /// Whether a ground that shades, `isGround`, holds three or more
    /// pixels beside one another, drawn solid, that its colors take in
    /// but that aren't settled in it, and that are unlike the settled
    /// ground nearest them, past ``groundLike``, both in their row and
    /// around them: a faint run like the ground's color, or like a shade
    /// it takes elsewhere in the frame, but not like the ground beside
    /// it. The ground is settled in its largest stretch of pixels within
    /// a few levels of every pixel beside them (`smooth`): a faint dot's
    /// or bar's inside is as smooth, and like the ground's colors, but
    /// stands apart from that stretch, so its edge isn't measured against
    /// it. So is a scroll bar's knob over a text, or a button's fill a
    /// text's frame reaches over: the frame isn't measured, and its text
    /// is kept though it reads well. A pixel beside what is drawn isn't
    /// asked, as glass darkens the ground beside a glyph, as its shadow,
    /// past the ground a few pixels away (DrillStep's chords,
    /// 2026-12-30).
    private static func holdsARunUnlikeTheGround(
        _ isGround: [Bool], in pixels: Pixels, smooth isSmooth: [Bool]
    ) -> Bool {
        let colors = pixels.colors
        let smoothGround = Set(isGround.indices.filter { isGround[$0] && isSmooth[$0] })
        let stretches = pixels.groups(of: smoothGround).map { $0.sorted() }
        let largest = stretches.max { ($0.count, $1[0]) < ($1.count, $0[0]) } ?? []
        let settled = Set(largest)
        let isSettled = isGround.indices.map { settled.contains($0) }
        let isLike = { (index: Int, nearest: [Int]) in
            !nearest.isEmpty
                && nearest.allSatisfy { contrast(colors[$0], colors[index]) < groundLike }
        }
        let unlike = isGround.indices.filter { index in
            isGround[index] && !isSettled[index]
                && pixels.neighbors(of: index).allSatisfy { isGround[$0] }
                && !isLike(index, pixels.nearestInItsRow(to: index, among: isSettled))
                && !isLike(index, pixels.nearest(to: index, among: isSettled))
        }
        return pixels.groups(of: Set(unlike)).contains { group in
            let run = group.map { colors[$0] }
            guard let most = commonest(in: counts(of: run)) else { return false }
            return run.filter { contrast($0, most) < sameStanding }.count >= 3
        }
    }

    /// How many sRGB levels a material's shading, with its dither, moves a
    /// pixel from those beside it, at most.
    static let shadeStep = 3

    /// How far, in pixels, an edge lies from the ground it blends into:
    /// a glyph's antialiasing reaches a pixel into it, and a thin stroke
    /// is all edge. A mix of the ground and a mark further in is drawn on
    /// something else, a chip, a badge or a highlight inside the frame,
    /// and is no edge of the mark.
    private static let edgeReach = 2

    /// The marks `pixels` draws on `ground`, in what isn't its, the
    /// commonest first: the color most of what is drawn shows, with its
    /// mixes with the ground within ``edgeReach`` of it, its edges, as
    /// `blend` reads them; then the same of what is left, until 98 in
    /// 100 of what is drawn is a mark's or its edges', the rest being
    /// where two marks' edges meet. Each run drawn solid in a mark's
    /// mixes, which no edge is, apart from the others, is a mark of its
    /// own (``fainterRuns(among:in:on:mark:)``), with its pixels and
    /// edges as a mark's. None where nothing but the ground is drawn. Nil
    /// past ``mostMarks``, or where what is left holds a mark too small
    /// to count (``holdsAnUnexplainedMark(_:in:among:blend:)``).
    static func marks(in pixels: Pixels, on ground: Ground, blend: EdgeBlend) -> [UInt32]? {
        let colors = pixels.colors
        let nearTheGround = pixels.within(edgeReach, of: ground.pixels)
        /// Whether the pixel at `index` is `mark`'s or one of its edges':
        /// a mix of the ground and the mark, by the ground or like the
        /// mark. A fainter run's pixels further from the ground are its
        /// own, so the icon a run of white's mixes draws, as graphite's
        /// gray icons are, is one mark, not a second of its gray beside it.
        func isOwn(_ index: Int, of mark: UInt32) -> Bool {
            isMix(colors[index], of: ground.color, and: mark, blend: blend)
                && (nearTheGround[index] || contrast(colors[index], mark) < groundLike)
        }
        var left = Set(colors.indices.filter { !ground.pixels[$0] })
        let drawn = left.count
        var marks: [UInt32] = []
        while left.count * 50 > drawn {
            guard marks.count < mostMarks,
                let mark = commonest(in: counts(of: left.lazy.map { colors[$0] }))
            else { return nil }
            let edges = left.filter { isOwn($0, of: mark) }
            marks.append(mark)
            left.subtract(edges)
            for fainter in fainterRuns(among: edges, in: pixels, on: ground, mark: mark) {
                marks.append(fainter)
                left = left.filter { !isOwn($0, of: fainter) }
            }
        }
        guard marks.count <= mostMarks,
            !holdsAnUnexplainedMark(left, in: pixels, among: ground.shades + marks, blend: blend)
        else { return nil }
        return marks
    }

    /// Whether `left`, drawn pixels no mark's edges hold, holds two or more
    /// beside one another that are a mix of no two of `colors`, the
    /// ground and the marks: a mark too small to count, as a faint dot of
    /// another hue after a text, which nothing would measure. One alone
    /// is where three colors meet, as at the corner of two marks' edges.
    private static func holdsAnUnexplainedMark(
        _ left: Set<Int>, in pixels: Pixels, among colors: [UInt32], blend: EdgeBlend
    ) -> Bool {
        let pairs = colors.indices.flatMap { first in
            colors.indices.dropFirst(first + 1).map { (colors[first], colors[$0]) }
        }
        let unexplained = left.filter { index in
            !pairs.contains { isMix(pixels.colors[index], of: $0.0, and: $0.1, blend: blend) }
        }
        return pixels.groups(of: unexplained).contains { $0.count >= 2 }
    }

    /// The colors of the runs drawn solid in `mark`'s mixes with
    /// `ground`'s color, among `edges`, the pixels of those mixes, the
    /// largest first: a fainter text or symbol of the mark's hue beside
    /// it, under 4.5:1 on the ground, which only its being drawn solid
    /// tells from the mark's edges, as both lie on the line between the
    /// two colors. Each pixel of a glyph's edge has one beside it that
    /// stands further from the ground's color, of the stroke it edges,
    /// whichever mark's; a run's have none but the ground's own, as a
    /// ground that shades can stand further from its color beside a run
    /// than the run does, and three or more lie together. A readable
    /// glyph's thinnest stroke at 2x, drawn between two pixels, is a run
    /// like it, but at 5:1 or more. Runs with two pixels or fewer between
    /// them are one drawing, in the color most of their pixels show, as a
    /// symbol's thin strokes draw fainter than its thick ones (graphite's
    /// Play icon, 2.8:1 beside 4.3:1); each drawing apart is a mark of
    /// its own, as a faint count after a row's name is beside graphite's
    /// gray icon, but one within ``sameStanding`` of another, a level of
    /// its dither.
    private static func fainterRuns(
        among edges: Set<Int>, in pixels: Pixels, on ground: Ground, mark: UInt32
    ) -> [UInt32] {
        let colors = pixels.colors
        let standing = { (index: Int) in contrast(colors[index], ground.color) }
        let tops = edges.filter { index in
            let own = standing(index)
            guard own < readable, contrast(colors[index], mark) >= groundLike else { return false }
            return pixels.neighbors(of: index).allSatisfy {
                ground.pixels[$0] || standing($0) <= own * sameStanding
            }
        }
        let runs = Set(pixels.groups(of: tops).filter { $0.count >= 3 }.joined())
        let isRun = colors.indices.map { runs.contains($0) }
        let reach = pixels.within(1, of: isRun)
        func drawn(_ drawing: [Int]) -> (count: Int, color: UInt32)? {
            let own = drawing.filter { isRun[$0] }
            return commonest(in: counts(of: own.map { colors[$0] })).map { (own.count, $0) }
        }
        let drawings = pixels.groups(of: Set(colors.indices.filter { reach[$0] }))
            .compactMap(drawn).sorted { ($0.count, $0.color) > ($1.count, $1.color) }
        var fainter: [UInt32] = []
        for drawing in drawings
        where !fainter.contains(where: { contrast($0, drawing.color) < sameStanding }) {
            fainter.append(drawing.color)
        }
        return fainter
    }

    /// How much further from the ground a pixel may stand than the one
    /// beside it and still stand alike, as a material's dither moves a
    /// solid run's pixels a level or two each way.
    static let sameStanding = 1.03

    /// How far, in sRGB levels, a mix of two colors may lie from the line
    /// between them: a dither moves a pixel a level or two each way, and
    /// the glyphs' edges measured lay within two and a half of it.
    private static let mixTolerance = 6.0

    /// How a glyph's edges blend into the ground they are drawn on, as
    /// a frame's reading takes them.
    enum EdgeBlend {
        /// In sRGB levels, on the straight line between the two colors.
        /// Every rule but the selection label's reads edges so. On the
        /// dark sidebar and on grays, the Mac's own blend lies within a
        /// level and a half of the line.
        case straight
        /// As the Mac blends text, in levels raised to the power 1.8, or
        /// straight. On a ground as saturated as the yellow selection, the
        /// Mac's blend lies up to eight levels off the straight line, past
        /// ``mixTolerance``, and white's edges read as a second mark. Only
        /// the selection label's rule, which asks whether a frame draws
        /// white alone, reads edges so: read so by every rule, hundreds of
        /// frames the window pictures hold, kept now, would be left out,
        /// some losing a mark under 4.5:1, each unchecked.
        case text
    }

    /// The power the Mac raises levels to as it blends text's edges.
    private static let textGamma = 1.8

    /// Whether `color` is a mix of `ground` and `glyph`: within
    /// ``mixTolerance`` sRGB levels of a blend of the two, as `blend`
    /// reads edges.
    private static func isMix(
        _ color: UInt32, of ground: UInt32, and glyph: UInt32, blend: EdgeBlend
    ) -> Bool {
        let (point, start, end) = (levels(color), levels(ground), levels(glyph))
        switch blend {
        case .straight:
            return isOnTheLine(point, from: start, to: end)
        case .text:
            return isOnTheLine(point, from: start, to: end)
                || isOnTheTextBlend(point, from: start, to: end)
        }
    }

    /// Whether `point` lies within ``mixTolerance`` of the straight line
    /// from `start` to `end`, in sRGB levels.
    private static func isOnTheLine(
        _ point: [Double], from start: [Double], to end: [Double]
    )
        -> Bool
    {
        let along = zip(end, start).map(-)
        let toPoint = zip(point, start).map(-)
        let share = nearestShare(toPoint, along: along)
        let away = zip(toPoint, along).map { $0 - share * $1 }
        return away.map { $0 * $0 }.reduce(0, +) <= mixTolerance * mixTolerance
    }

    /// Whether `point` lies within ``mixTolerance`` sRGB levels of a blend
    /// of `start` and `end` made as the Mac blends text's edges, in
    /// levels raised to the power ``textGamma``.
    private static func isOnTheTextBlend(
        _ point: [Double], from start: [Double], to end: [Double]
    ) -> Bool {
        let lift = { (levels: [Double]) in levels.map { pow($0 / 255, textGamma) } }
        let (liftedStart, liftedEnd) = (lift(start), lift(end))
        let along = zip(liftedEnd, liftedStart).map(-)
        let share = nearestShare(zip(lift(point), liftedStart).map(-), along: along)
        let blend = zip(liftedStart, along).map { pow($0 + share * $1, 1 / textGamma) * 255 }
        let away = zip(point, blend).map(-)
        return away.map { $0 * $0 }.reduce(0, +) <= mixTolerance * mixTolerance
    }

    /// The share of `along`, 0 to 1, whose end lies nearest `toPoint`,
    /// both from the same start.
    private static func nearestShare(_ toPoint: [Double], along: [Double]) -> Double {
        let length = along.map { $0 * $0 }.reduce(0, +)
        return length > 0 ? min(max(zip(toPoint, along).map(*).reduce(0, +) / length, 0), 1) : 0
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

        /// Whether each pixel lies within `reach` pixels, across, down or
        /// corner to corner, of one `marked` says is so.
        func within(_ reach: Int, of marked: [Bool]) -> [Bool] {
            let height = colors.count / width
            let across = marked.indices.map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: width)
                let columns = max(column - reach, 0)...min(column + reach, width - 1)
                return columns.contains { marked[row * width + $0] }
            }
            return across.indices.map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: width)
                let rows = max(row - reach, 0)...min(row + reach, height - 1)
                return rows.contains { across[$0 * width + column] }
            }
        }

        /// Whether each pixel lies within ``WindowPicture/shadeStep``
        /// levels of every pixel beside it, in red, green and blue: where
        /// a material shades, not where an edge steps across from one
        /// color to another. Each pair beside one another is compared
        /// once, for the whole frame: a walk over a large frame asked it
        /// of each pixel many times.
        func smoothness() -> [Bool] {
            let height = colors.count / width
            let step = WindowPicture.shadeStep
            let isStep = { (first: UInt32, second: UInt32) in
                abs(Int(first >> 16 & 0xFF) - Int(second >> 16 & 0xFF)) > step
                    || abs(Int(first >> 8 & 0xFF) - Int(second >> 8 & 0xFF)) > step
                    || abs(Int(first & 0xFF) - Int(second & 0xFF)) > step
            }
            let onward = [(0, 1), (1, -1), (1, 0), (1, 1)]
            var isSmooth = [Bool](repeating: true, count: colors.count)
            for index in colors.indices {
                let (row, column) = index.quotientAndRemainder(dividingBy: width)
                for (down, across) in onward
                where row + down < height && (0..<width).contains(column + across) {
                    let other = (row + down) * width + column + across
                    if isStep(colors[index], colors[other]) {
                        isSmooth[index] = false
                        isSmooth[other] = false
                    }
                }
            }
            return isSmooth
        }

        /// The pixels nearest the one at `index` in its row, left and
        /// right, of those `marked` says are so.
        func nearestInItsRow(to index: Int, among marked: [Bool]) -> [Int] {
            let start = index - index % width
            let left = (start..<index).last { marked[$0] }
            let right = ((index + 1)..<(start + width)).first { marked[$0] }
            return [left, right].compactMap { $0 }
        }

        /// The pixels nearest the one at `index` of those `marked` says
        /// are so: all those the least reach away, across, down or corner
        /// to corner, up to ``WindowPicture/nearestReach``, none further.
        func nearest(to index: Int, among marked: [Bool]) -> [Int] {
            let height = colors.count / width
            let (row, column) = index.quotientAndRemainder(dividingBy: width)
            for reach in 1...WindowPicture.nearestReach {
                let rows = max(row - reach, 0)...min(row + reach, height - 1)
                let columns = max(column - reach, 0)...min(column + reach, width - 1)
                let ring = rows.flatMap { other in
                    columns.filter { max(abs(other - row), abs($0 - column)) == reach }
                        .map { other * width + $0 }
                }
                let found = ring.filter { marked[$0] }
                if !found.isEmpty { return found }
            }
            return []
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
