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

    /// The share of the shorter of two sections they overlap by, at
    /// least, to be the same part of the song (``isSamePart(as:leeway:)``).
    public static let samePartOverlap = 0.8

    /// Whether `other` is the same part of the song as this one, marked
    /// apart (found in the sound, or marked again by hand): each edge
    /// within `leeway` seconds of its own, a bar as the player looks,
    /// and the two overlapping by at least 80% of the shorter
    /// (``samePartOverlap``). So a chorus found a beat inside one kept
    /// is that chorus, and a riff inside a verse isn't the verse.
    public func isSamePart(as other: SongSection, leeway: Double) -> Bool {
        // A hundredth of a second for the seconds' rounding.
        let tolerance = 0.01
        guard abs(start - other.start) <= leeway + tolerance,
            abs(end - other.end) <= leeway + tolerance
        else { return false }
        let overlap = min(end, other.end) - max(start, other.start)
        let shorter = min(end - start, other.end - other.start)
        return overlap + tolerance >= Self.samePartOverlap * shorter
    }

    /// How far its edges are from `other`'s, together: the closer of two
    /// same parts is the nearer.
    fileprivate func distance(to other: SongSection) -> Double {
        abs(start - other.start) + abs(end - other.end)
    }

    /// How long it lasts.
    fileprivate var durationSeconds: Double { end - start }

    /// Whether, both under `seconds`, it is the one playing there before
    /// `other`: starting or going on there before ending there, then the
    /// person's before a suggestion, then the shorter, then the later to
    /// start.
    fileprivate func plays(before other: SongSection, at seconds: Double) -> Bool {
        let (goesOn, otherGoesOn) = (end > seconds, other.end > seconds)
        if goesOn != otherGoesOn { return goesOn }
        if isConfirmed != other.isConfirmed { return isConfirmed }
        if durationSeconds != other.durationSeconds {
            return durationSeconds < other.durationSeconds
        }
        return start > other.start
    }

    /// Whether it and `other` share some of the song, each drawn at least
    /// `shortest` seconds long: more than the moment where one ends as the
    /// other starts.
    fileprivate func overlaps(_ other: SongSection, eachAtLeast shortest: Double) -> Bool {
        let drawnEnd = max(end, start + shortest)
        let otherDrawnEnd = max(other.end, other.start + shortest)
        return start < otherDrawnEnd - SongSections.tolerance
            && other.start < drawnEnd - SongSections.tolerance
    }

    /// This section, a suggestion, with an edge moved to meet `saved`, the
    /// person's section beside it, when `saved` reaches into it across that
    /// edge by no more than `leeway` seconds, a bar of the song, and on
    /// past the edge by more: kept so, as the person's edge is on the beat
    /// and a guess on a whole second. As it is otherwise: a part inside
    /// it, however short, or across its edge by under a bar each side, as
    /// a transition spot is, lies beneath it and moves nothing.
    public func meeting(_ saved: SongSection, leeway: Double) -> SongSection {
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
/// row of its own beneath the one around it (``rows(eachAtLeast:)``).
public struct SongSections: Equatable, Sendable {
    /// The sections, in song order: by where each starts, the longer first
    /// where two start together, as next and previous section step through
    /// them and VoiceOver reads them.
    public private(set) var all: [SongSection] = []

    /// A hundredth of a second, for the seconds' rounding.
    fileprivate static let tolerance = 0.01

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

    /// The section playing at `seconds`, if any: the first of
    /// ``holding(_:)``, the innermost of the person's there, else the
    /// innermost suggestion.
    public func section(at seconds: Double) -> SongSection? {
        holding(seconds).first
    }

    /// The sections under `seconds`, the one playing there first: the
    /// person's before suggestions, the innermost first (the shorter, then
    /// the later to start), and one ending there after those starting, so
    /// a click on a section, which plays from its start, plays it. A
    /// section's rig, where it has none, is the next one's here.
    public func holding(_ seconds: Double) -> [SongSection] {
        all.filter { $0.range.contains(seconds) }.sorted { $0.plays(before: $1, at: seconds) }
    }

    /// The sections in rows, as the strip draws them, the top row first and
    /// each row in song order. Each is whole, on the first row where it
    /// overlaps none, the longer placed first: so a section keeps the row
    /// above any part lying inside it or across its edge, however short,
    /// nesting taking as many rows as it needs, and the song's form keeps
    /// the top. Which are saved plays no part, so Looks Right moves none.
    /// Each is taken to last at least `shortest` seconds, as a band too
    /// short for its name is drawn wider, so no band is drawn over another.
    public func rows(eachAtLeast shortest: Double = 0) -> [[SongSection]] {
        let longestFirst = all.indices.sorted { first, second in
            let (one, other) = (all[first].durationSeconds, all[second].durationSeconds)
            return one != other ? one > other : first < second
        }
        var rows: [[SongSection]] = []
        for section in longestFirst.map({ all[$0] }) {
            if let row = rows.firstIndex(where: { row in
                !row.contains { $0.overlaps(section, eachAtLeast: shortest) }
            }) {
                rows[row].append(section)
            } else {
                rows.append([section])
            }
        }
        return rows.map { $0.sorted(by: Self.inSongOrder) }
    }

    /// The section `section` lies inside, or across the edge of: the
    /// shortest of those longer than it holding its middle, the later to
    /// start where two meet there; nil when it lies in none. A nested band
    /// is read with it: "Hard bar, in Chorus".
    public func around(_ section: SongSection) -> SongSection? {
        let middle = (section.start + section.end) / 2
        return all.filter {
            $0.durationSeconds > section.durationSeconds && $0.range.contains(middle)
        }
        .min { ($0.durationSeconds, -$0.start) < ($1.durationSeconds, -$1.start) }
    }

    /// The section Next Section goes to from `seconds`: the first to start
    /// after it, the longer where two start together.
    public func section(startingAfter seconds: Double) -> SongSection? {
        all.first { $0.start > seconds + Self.tolerance }
    }

    /// The section Previous Section goes to from `seconds`: the last to
    /// start before it, the longer where two start together.
    public func section(startingBefore seconds: Double) -> SongSection? {
        guard let start = all.last(where: { $0.start < seconds })?.start else { return nil }
        return all.first { $0.start == start }
    }

    /// The section `loop` spans: one it holds whole, reaching past each
    /// edge by no more than `leeway` seconds, as a player loops from a beat
    /// early to catch a pickup, or a bar late to land. Looping a section
    /// sets the loop to it exactly. The closest fit first, and a confirmed
    /// section before a suggestion over the same stretch, as one saved
    /// from a suggestion's loop is.
    public func section(spanning loop: ClosedRange<Double>, leeway: Double) -> SongSection? {
        let reach = -0.01...(leeway + 0.01)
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

    /// Adds `section`, keeping song order.
    public mutating func add(_ section: SongSection) {
        all.append(section)
        all.sort(by: Self.inSongOrder)
    }

    /// Adds `section`, as the person saved it, confirmed; `leeway` is a bar
    /// of the song, in seconds, whatever the speed. One that is the same
    /// part as a suggestion (``SongSection/isSamePart(as:leeway:)``, the
    /// nearest) is that suggestion, confirmed with the name and edges
    /// saved, keeping its identity, so the runs looped over it stay its,
    /// and no stretch holds both. Each other suggestion it reaches into by
    /// under a bar, across one edge, meets it there
    /// (``SongSection/meeting(_:leeway:)``); one it lies inside or across
    /// stays whole, beneath or above it.
    public mutating func save(_ section: SongSection, leeway: Double) {
        var saved = section
        saved.isConfirmed = true
        let suggestions = all.filter {
            !$0.isConfirmed && $0.isSamePart(as: section, leeway: leeway)
        }
        if let suggestion = Self.nearest(suggestions, to: section) {
            saved.id = suggestion.id
            remove(suggestion.id)
        }
        all = all.map { $0.isConfirmed ? $0 : $0.meeting(saved, leeway: leeway) }
        add(saved)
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
