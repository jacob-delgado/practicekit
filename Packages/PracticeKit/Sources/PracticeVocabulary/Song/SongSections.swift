import Foundation

/// A named part of a song (Verse, Chorus, Solo) to jump to and loop, the
/// same for everyone who practices the song.
public struct SongSection: Equatable, Sendable, Identifiable {
    /// The identity, stable when the section is renamed or moved: what
    /// history names it by.
    public var id: SectionID
    /// The name shown on the waveform.
    public var name: String
    /// Where it starts, in seconds.
    public var start: Double
    /// Where it ends, in seconds.
    public var end: Double
    /// Whether the person confirmed it; a suggested section is not
    /// confirmed until they say it looks right.
    public var isConfirmed: Bool

    /// A section called `name` from `start` to `end` seconds, a new one
    /// unless `id` names one kept.
    public init(
        id: SectionID = SectionID(), name: String, start: Double, end: Double,
        isConfirmed: Bool = true
    ) {
        self.id = id
        self.name = name
        self.start = min(start, end)
        self.end = max(start, end)
        self.isConfirmed = isConfirmed
    }

    /// The section as a range of seconds.
    public var range: ClosedRange<Double> { start...end }

    /// The share of the longer of two sections they overlap by, at least,
    /// to be the same part of the song (``isSamePart(as:leeway:)``).
    public static let samePartOverlap = 0.8

    /// Whether `other` is the same part of the song as this one, marked
    /// apart (found in the sound, or marked again by hand): each edge
    /// within `leeway` seconds of its own, a bar as the player looks,
    /// and the two overlapping by at least 80% of the longer
    /// (``samePartOverlap``). So a chorus found a beat inside one kept
    /// is that chorus, and neither a riff inside a verse nor two bars
    /// in the middle of a four-bar pre-chorus is the part around it.
    public func isSamePart(as other: SongSection, leeway: Double) -> Bool {
        let tolerance = SongSections.tolerance
        guard abs(start - other.start) <= leeway + tolerance,
            abs(end - other.end) <= leeway + tolerance
        else { return false }
        let longer = max(durationSeconds, other.durationSeconds)
        return shared(with: other) + tolerance >= Self.samePartOverlap * longer
    }

    /// How far its edges are from `other`'s, together: the closer of two
    /// same parts is the nearer.
    fileprivate func distance(to other: SongSection) -> Double {
        abs(start - other.start) + abs(end - other.end)
    }

    /// How long it lasts.
    fileprivate var durationSeconds: Double { end - start }

    /// How much of the song it shares with `other`, in seconds.
    fileprivate func shared(with other: SongSection) -> Double {
        max(0, min(end, other.end) - max(start, other.start))
    }

    /// Whether it lies inside `other`, the longer, as a hard bar lies in
    /// a chorus.
    fileprivate func liesInside(_ other: SongSection) -> Bool {
        durationSeconds < other.durationSeconds
            && start >= other.start - SongSections.tolerance
            && end <= other.end + SongSections.tolerance
    }

    /// Whether it lies across an edge of `other`, the longer, with more
    /// than a quarter of it in `other`, as a spot leading into the chorus
    /// lies across where the verse meets it. Less than that, as a
    /// section saved with a bar before it reaches into the one before,
    /// and the two only meet.
    fileprivate func liesAcross(_ other: SongSection) -> Bool {
        durationSeconds < other.durationSeconds && !liesInside(other)
            && shared(with: other) > durationSeconds / 4
    }

    /// Whether it is a part marked in `other`: inside it, or across its
    /// edge.
    fileprivate func isNested(in other: SongSection) -> Bool {
        liesInside(other) || liesAcross(other)
    }

    /// Whether, the two holding the same moment, it plays there rather
    /// than `other`: it is marked in `other`, or the two only meet and
    /// it starts later, whichever is the longer, so the answer never
    /// flips as one of them is moved.
    fileprivate func plays(over other: SongSection) -> Bool {
        if isNested(in: other) { return true }
        if other.isNested(in: self) { return false }
        return start > other.start
    }

    /// Whether it holds all of `stretch`: a moment anywhere in it, or a
    /// stretch from its start to its end at most.
    fileprivate func holds(_ stretch: ClosedRange<Double>) -> Bool {
        guard stretch.lowerBound < stretch.upperBound else {
            return range.contains(stretch.lowerBound)
        }
        return start <= stretch.lowerBound + SongSections.tolerance
            && end >= stretch.upperBound - SongSections.tolerance
    }

    /// Whether a run over `stretch` plays all of it, as a run over a
    /// chorus plays a hard bar inside it: clean, it counts for it too.
    public func isPlayedWhole(by stretch: ClosedRange<Double>) -> Bool {
        stretch.lowerBound <= start + SongSections.tolerance
            && stretch.upperBound >= end - SongSections.tolerance
    }

    /// Whether it goes on past `stretch`, a moment: of the sections
    /// holding a moment, one ending there plays only after those going
    /// on, so a click on a section, which plays from its start, plays it.
    /// Every one holding a longer stretch goes on.
    fileprivate func goesOn(past stretch: ClosedRange<Double>) -> Bool {
        stretch.lowerBound < stretch.upperBound || end > stretch.upperBound
    }

    /// Whether it and `other` can be drawn on one row: they share no
    /// more of the song than a quarter of the shorter, as a section saved
    /// with a bar before it shares with the one before.
    fileprivate func canShareARow(with other: SongSection) -> Bool {
        shared(with: other) <= min(durationSeconds, other.durationSeconds) / 4
    }

    /// Whether it starts or ends within a hundredth of a second of `seconds`.
    public func hasEdge(at seconds: Double) -> Bool {
        abs(start - seconds) <= SongSections.tolerance
            || abs(end - seconds) <= SongSections.tolerance
    }

    /// This section, a suggestion, with an edge moved to meet `saved`, the
    /// person's section beside it, when `saved` reaches into it across that
    /// edge by no more than `leeway` seconds, a bar of the song, and on
    /// past the edge by more: kept so, as the person listened for where
    /// their section starts and ends. As it is otherwise: a part inside
    /// it, however short, or across its edge by under a bar each side, as
    /// a transition spot is, lies beneath it and moves nothing.
    fileprivate func meeting(_ saved: SongSection, leeway: Double) -> SongSection {
        let within = leeway + SongSections.tolerance
        var met = self
        if saved.start > start, saved.start < end, end - saved.start <= within,
            saved.end - end > within
        {
            met.end = saved.start
        } else if saved.end < end, saved.end > start, saved.end - start <= within,
            start - saved.start > within
        {
            met.start = saved.end
        }
        return met
    }
}

/// A song's sections, ordered by where they start. One may lie inside
/// another, as a hard bar marked in a chorus does, or across where two
/// meet, as a spot leading into the chorus does: each stays whole, on a
/// row of its own beneath the one around it (``rows()``). Two questions
/// of them name a section for everything else: the part practiced over a
/// stretch of the song (``section(practicedOver:)``), and the section of
/// the song's form at a moment (``formSection(at:)``).
public struct SongSections: Equatable, Sendable {
    /// The sections, in song order: by where each starts, the longer first
    /// where two start together, as next and previous section step through
    /// them and VoiceOver reads them.
    public private(set) var all: [SongSection] = []

    /// A hundredth of a second, for the seconds' rounding: two edges as
    /// near are one.
    static let tolerance = 0.01

    /// No sections.
    public init() {}

    /// The given sections, put in song order.
    public init(_ sections: [SongSection]) {
        all = sections.sorted(by: Self.inSongOrder)
    }

    /// Whether `first` comes before `second` in song order: it starts
    /// earlier, or with it and lasts longer.
    private static func inSongOrder(_ first: SongSection, _ second: SongSection) -> Bool {
        first.start != second.start
            ? first.start < second.start : first.durationSeconds > second.durationSeconds
    }

    /// The section playing at `seconds`, if any: the part practiced there
    /// (``section(practicedOver:)``), the innermost of the person's, else
    /// the innermost suggestion.
    public func section(at seconds: Double) -> SongSection? {
        section(practicedOver: seconds...seconds)
    }

    /// The part being practiced over `stretch`, a loop or a run, or a
    /// moment of the song: the innermost of the person's sections holding
    /// all of it, else the innermost suggestion (``holding(all:)``).
    /// A miss on a loop over most of the chorus is a miss in the chorus,
    /// not in a hard bar its middle falls in. Where none holds all of it,
    /// as a loop across where a verse meets the chorus, the form's
    /// section at its middle (``formSection(at:)``). At a moment where one
    /// section ends and another starts, the one starting, as a click on a
    /// section plays it from its start.
    public func section(practicedOver stretch: ClosedRange<Double>) -> SongSection? {
        let holding = holding(all: stretch)
        let goingOn = holding.prefix { $0.goesOn(past: stretch) }
        let held = goingOn.isEmpty ? holding[...] : goingOn
        if let first = held.first(where: \.isConfirmed) ?? held.first { return first }
        return formSection(at: (stretch.lowerBound + stretch.upperBound) / 2)
    }

    /// The section of the song's form at `seconds`: of those there, the
    /// one marked in none of the others, as the chorus is around a hard
    /// bar; the later to start where two only meet. Saved or suggested
    /// alike: what the song is doing there, as its chords are placed. A
    /// span saved over several (``isSpan(_:)``) is none, unless nothing
    /// else is there.
    public func formSection(at seconds: Double) -> SongSection? {
        let holding = holding(seconds)
        let form = holding.filter { !isSpan($0) }
        let among = form.isEmpty ? holding : form
        return among.first { inner in !among.contains { inner.isNested(in: $0) } }
    }

    /// Whether `section` groups sections of the form rather than being
    /// one: two or more lie inside it, together playing more than three
    /// quarters of it, as a "Verse and chorus" saved over both does, or
    /// the whole song saved; a chorus with a spot or two in it is one.
    public func isSpan(_ section: SongSection) -> Bool {
        let inside = all.filter { $0.id != section.id && $0.liesInside(section) }
        guard inside.count >= 2 else { return false }
        return Self.seconds(playedBy: inside) > section.durationSeconds * 3 / 4
    }

    /// How long `sections` play together, in seconds, what two share
    /// counted once.
    private static func seconds(playedBy sections: [SongSection]) -> Double {
        var played = 0.0
        var reached = -Double.infinity
        for section in sections.sorted(by: { $0.start < $1.start }) {
            played += max(section.end - max(section.start, reached), 0)
            reached = max(reached, section.end)
        }
        return played
    }

    /// The sections under `seconds`, the one playing there first
    /// (``holding(all:)``).
    public func holding(_ seconds: Double) -> [SongSection] {
        holding(all: seconds...seconds)
    }

    /// The sections holding all of `stretch`, the innermost first: one
    /// marked in another before it, the later to start where two only
    /// meet, then the shorter, then the later to start; and, for a moment,
    /// one ending there after those going on. Saved and suggested alike:
    /// a section's rig, where it has none, is the next one's here.
    public func holding(all stretch: ClosedRange<Double>) -> [SongSection] {
        let holders = all.filter { $0.holds(stretch) }
        return holders.map { section in
            Holder(
                section: section, goesOn: section.goesOn(past: stretch),
                depth: holders.count { section.plays(over: $0) })
        }
        .sorted(by: Holder.isInner)
        .map(\.section)
    }

    /// A section holding a stretch, ranked for ``holding(all:)``.
    private struct Holder {
        let section: SongSection
        /// Whether it goes on past the stretch: a moment where one ends is
        /// the next one's.
        let goesOn: Bool
        /// How many of the others holding the stretch it plays over.
        let depth: Int

        /// Whether `first` is the inner of the two.
        static func isInner(_ first: Holder, _ second: Holder) -> Bool {
            if first.goesOn != second.goesOn { return first.goesOn }
            if first.depth != second.depth { return first.depth > second.depth }
            let (one, other) = (first.section, second.section)
            if one.durationSeconds != other.durationSeconds {
                return one.durationSeconds < other.durationSeconds
            }
            return one.start > other.start
        }
    }

    /// Where a section lies among the others.
    public enum Setting: Equatable, Sendable {
        /// Inside these, the innermost first: a bend in a solo's last bars
        /// lies inside them and inside the solo.
        case inside([SongSection])
        /// Across the edge of each of these, in song order: a spot leading
        /// into the chorus lies across where the verse meets it.
        case across([SongSection])
    }

    /// Where `section` lies: inside the sections it is marked in, or
    /// across them; nil for one of the form, marked in none. A part is
    /// played back out through them: "then all of Solo end, then all of
    /// Solo".
    public func setting(of section: SongSection) -> Setting? {
        let around = all.filter { $0.id != section.id }
        let inside = around.filter(section.liesInside)
        if !inside.isEmpty {
            return .inside(inside.sorted { $0.durationSeconds < $1.durationSeconds })
        }
        let across = around.filter(section.liesAcross)
        return across.isEmpty ? nil : .across(across)
    }

    /// The sections in rows, as the strip draws them, the top row first
    /// and each row in song order. Each is whole, beneath every section it
    /// is marked in, inside or across the edge, and on the first such row
    /// beside none it overlaps: so the longer of two that overlap keeps
    /// the row above, and nesting takes as many rows as it needs. Only
    /// where they lie moves a section: not how wide it is drawn, nor
    /// whether it is saved, so Looks Right moves none, and two of the form
    /// meeting by under a quarter of the shorter share a row, the band
    /// drawn first clipped where the other starts.
    public func rows() -> [[SongSection]] {
        var rows: [[SongSection]] = []
        var rowOf: [SectionID: Int] = [:]
        let outerFirst = all.indices.sorted { first, second in
            let (one, other) = (all[first].durationSeconds, all[second].durationSeconds)
            return one != other ? one > other : first < second
        }
        for section in outerFirst.map({ all[$0] }) {
            let beneath = all.filter { section.isNested(in: $0) }.compactMap { rowOf[$0.id] }
            var row = (beneath.max() ?? -1) + 1
            while row < rows.count,
                rows[row].contains(where: { !$0.canShareARow(with: section) })
            {
                row += 1
            }
            if row == rows.count { rows.append([]) }
            rows[row].append(section)
            rowOf[section.id] = row
        }
        return rows.map { $0.sorted(by: Self.inSongOrder) }
    }

    /// The band Next Section goes to from `current`, the band named, with
    /// the song at `seconds`: band by band, in song order, so every band
    /// is reached, two starting together, within a hundredth of a second,
    /// included, the longer first. One starting with `current` is next
    /// only while the song is within a second of their start; else the
    /// first to start ahead.
    public func section(after current: SongSection?, at seconds: Double) -> SongSection? {
        let isAhead = { (section: SongSection) in section.start > seconds + Self.tolerance }
        guard let current, let index = all.firstIndex(where: { $0.id == current.id }) else {
            return all.first(where: isAhead)
        }
        let nearItsStart = seconds < current.start + Self.restartSeconds
        return all[(index + 1)...].first {
            isAhead($0) || (nearItsStart && abs($0.start - current.start) <= Self.tolerance)
        }
    }

    /// The band Previous Section goes to from `current`, the band named,
    /// with the song at `seconds`: its own start once it has played a
    /// second, else the band before it in song order; with none named,
    /// the last to start a second or more before.
    public func section(before current: SongSection?, at seconds: Double) -> SongSection? {
        guard let current, let index = all.firstIndex(where: { $0.id == current.id }) else {
            return all.last { $0.start < seconds - Self.restartSeconds }
        }
        if seconds > current.start + Self.restartSeconds { return current }
        return index > 0 ? all[index - 1] : nil
    }

    /// How long a section plays, in seconds, before Previous Section goes
    /// back to its own start rather than to the one before, as a player's
    /// previous track does.
    private static let restartSeconds = 1.0

    /// The section `loop` spans: one it holds whole, reaching past each
    /// edge by no more than `leeway` seconds, as a player loops from a beat
    /// early to catch a pickup, or a bar late to land. Looping a section
    /// sets the loop to it exactly. The closest fit first, and a confirmed
    /// section before a suggestion over the same stretch, as one saved
    /// from a suggestion's loop is.
    public func section(spanning loop: ClosedRange<Double>, leeway: Double) -> SongSection? {
        let reach = -Self.tolerance...(leeway + Self.tolerance)
        let fits = all.compactMap { section -> (section: SongSection, overhang: Double)? in
            let early = section.start - loop.lowerBound
            let late = loop.upperBound - section.end
            guard reach.contains(early), reach.contains(late) else { return nil }
            return (section, max(early, 0) + max(late, 0))
        }
        return fits.min {
            ($0.overhang, $0.section.isConfirmed ? 0 : 1) < (
                $1.overhang, $1.section.isConfirmed ? 0 : 1
            )
        }?.section
    }

    /// The section that is the same part of the song as `section`
    /// (``SongSection/isSamePart(as:leeway:)``), the nearest first; nil
    /// for none.
    public func samePart(as section: SongSection, leeway: Double) -> SongSection? {
        Self.nearest(all.filter { $0.isSamePart(as: section, leeway: leeway) }, to: section)
    }

    /// Of `sections`, the one whose edges are nearest `section`'s.
    private static func nearest(_ sections: [SongSection], to section: SongSection) -> SongSection?
    {
        sections.min { $0.distance(to: section) < $1.distance(to: section) }
    }

    /// The leeway, in seconds, a guess's edge is judged by against a
    /// section the person marked on the beat, where a bar of the song is
    /// `bar` seconds: the bar, and at least a second and a half, as a
    /// guess's edge is on a whole second, up to a second off its beat.
    public static func guessLeeway(bar: Double) -> Double {
        max(bar, 1.5)
    }

    /// Adds `section`, keeping song order.
    public mutating func add(_ section: SongSection) {
        all.append(section)
        all.sort(by: Self.inSongOrder)
    }

    /// Adds `section`, as the person saved it, confirmed; `leeway` is a bar
    /// of the song, in seconds, whatever the speed, judging a guess's edge
    /// by ``guessLeeway(bar:)``. One that is the same part as a suggestion
    /// (``SongSection/isSamePart(as:leeway:)``, the nearest) is that
    /// suggestion, confirmed with the name and edges saved, keeping its
    /// identity, so the runs looped over it stay its, and no stretch holds
    /// both. A part of the form beside a suggestion, reaching into it by
    /// under a bar across one edge and on past it by more, moves that
    /// edge to meet it (``meetingSaved(_:amid:leeway:)``); a spot marked in
    /// a suggestion, inside it or across its edge, as a pickup or a
    /// landing is, moves none, and lies beneath it.
    public mutating func save(_ section: SongSection, leeway: Double) {
        let guessLeeway = Self.guessLeeway(bar: leeway)
        var saved = section
        saved.isConfirmed = true
        let suggestions = all.filter {
            !$0.isConfirmed && $0.isSamePart(as: section, leeway: guessLeeway)
        }
        if let suggestion = Self.nearest(suggestions, to: section) {
            saved.id = suggestion.id
            remove(suggestion.id)
        }
        let others = all.filter { !$0.isConfirmed }
        let neighbors = SongSections([saved])
        all = all.map {
            $0.isConfirmed ? $0 : neighbors.meetingSaved($0, amid: others, leeway: leeway)
        }
        add(saved)
    }

    /// `suggestion`, with an edge moved to meet each section of the
    /// person's here beside it in the song's form: one reaching into it
    /// across that edge by no more than ``guessLeeway(bar:)``, `leeway`
    /// being a bar, and on past the edge by more, as the person listened
    /// for their edge and the finder only guessed. A section of theirs
    /// marked in any of `suggestions`, inside or across the edge, as a
    /// pickup or a landing spot is, is no neighbor and moves no edge; nor
    /// does one inside `suggestion`.
    public func meetingSaved(
        _ suggestion: SongSection, amid suggestions: [SongSection], leeway: Double
    ) -> SongSection {
        let guessLeeway = Self.guessLeeway(bar: leeway)
        return all.filter { saved in
            saved.isConfirmed && !suggestions.contains { saved.isNested(in: $0) }
        }
        .reduce(suggestion) { $0.meeting($1, leeway: guessLeeway) }
    }

    /// Replaces the section with the same identity.
    public mutating func update(_ section: SongSection) {
        guard let index = all.firstIndex(where: { $0.id == section.id }) else { return }
        all[index] = section
        all.sort(by: Self.inSongOrder)
    }

    /// Removes the section `id`.
    public mutating func remove(_ id: SongSection.ID) {
        all.removeAll { $0.id == id }
    }
}

extension SongSections {
    /// Moves each suggestion's edges onto `barStarts`, the bars the click
    /// counts in the song, `songSeconds` long, for edges heard `late`
    /// seconds after the change: each to the bar start nearest it, the
    /// later of two as near, within half a bar of it, the bar's length
    /// where the edge lies; left as it is where no bar starts that near.
    /// Edges two suggestions share move together. The song's start and
    /// end never move, nor an edge a saved section starts or ends at, nor
    /// a saved section: a suggestion that would close up keeps its edges,
    /// as do those it shares them with.
    public mutating func snapSuggestions(
        to barStarts: [Double], songSeconds: Double, edgesLateBy late: Double
    ) {
        let saved = all.filter(\.isConfirmed)
        let stays = { (edge: Double) in
            edge <= Self.tolerance || edge >= songSeconds - Self.tolerance
                || saved.contains { $0.hasEdge(at: edge) }
        }
        let suggestions = all.filter { !$0.isConfirmed }
        var moved: [Double: Double] = [:]
        for edge in suggestions.flatMap({ [$0.start, $0.end] }) where !stays(edge) {
            moved[edge] = Self.barStart(nearest: edge - late, among: barStarts)
        }
        while let closing = suggestions.first(where: { section in
            (moved[section.start] != nil || moved[section.end] != nil)
                && (moved[section.end] ?? section.end)
                    <= (moved[section.start] ?? section.start) + Self.tolerance
        }) {
            moved[closing.start] = nil
            moved[closing.end] = nil
        }
        all = all.map { section in
            guard !section.isConfirmed else { return section }
            var snapped = section
            snapped.start = moved[section.start] ?? section.start
            snapped.end = moved[section.end] ?? section.end
            return snapped
        }
        all.sort(by: Self.inSongOrder)
    }

    /// Of `barStarts`, in order, the one nearest `seconds`, the later of
    /// two as near, within half a bar of it: the bar's length where it
    /// lies, the first's or the last's beyond them. Nil for none so near.
    private static func barStart(nearest seconds: Double, among barStarts: [Double]) -> Double? {
        guard barStarts.count > 1 else { return nil }
        let after = barStarts.firstIndex { $0 >= seconds } ?? barStarts.count
        let barEnd = min(max(after, 1), barStarts.count - 1)
        let bar = barStarts[barEnd] - barStarts[barEnd - 1]
        let nearest = [after - 1, after].filter(barStarts.indices.contains).map { barStarts[$0] }
            .min { first, second in
                let (one, other) = (abs(first - seconds), abs(second - seconds))
                return one != other ? one < other : first > second
            }
        guard let nearest, abs(nearest - seconds) <= bar / 2 + tolerance else { return nil }
        return nearest
    }
}
