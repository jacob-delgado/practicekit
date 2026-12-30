import Theory

/// A song's chords in time: each starts at its time and lasts until the
/// next, one at a time. A first draft comes from the sound; the person
/// corrects it. The journal keeps it, the same for everyone.
public struct ChordTimeline: Equatable, Sendable {
    /// One chord and when it starts.
    public struct Change: Equatable, Sendable {
        /// When it starts, in seconds.
        public var time: Double
        /// The chord.
        public var chord: Chord

        /// `chord` from `time`.
        public init(time: Double, chord: Chord) {
            self.time = time
            self.chord = chord
        }
    }

    /// Where the chords came from: what a new draft from the sound would
    /// replace.
    public enum Source: Equatable, Sendable {
        /// Found in the sound, as found.
        case found
        /// Found in the sound, then changed by a person.
        case corrected
        /// Added by a person, never found.
        case added

        /// Where they come from once a person changes them: found ones are
        /// corrected, and added ones still added.
        var changed: Source { self == .found ? .corrected : self }
    }

    /// The changes, by time.
    public private(set) var changes: [Change] = []
    /// Where they came from, so a new draft doesn't replace a person's
    /// work without asking.
    public private(set) var source = Source.found

    /// Whether a person changed them, found or added, and any are left: a
    /// new draft replaces their work only once they say so. None left is
    /// no one's work to lose, however they went.
    public var isChangedByAPerson: Bool { source != .found && !changes.isEmpty }

    /// The changes given, by time, from `source`.
    public init(changes: [Change] = [], source: Source = .found) {
        self.changes = Self.tidy(changes)
        self.source = source
    }

    /// The change sounding at `time`: the last to have started.
    public func index(at time: Double) -> Int? {
        changes.lastIndex { $0.time <= time }
    }

    /// The first change to start after `time`, if any.
    public func next(after time: Double) -> Int? {
        changes.firstIndex { $0.time > time }
    }

    /// How many of `beats` (the song's, in seconds) are counted from the
    /// one playing at `time` to the next change, which comes on the beat
    /// nearest it: 4 on a bar's first beat with the change on the next
    /// bar's, 1 on the beat before it. Nil without beats or a change ahead.
    public func beatsUntilNextChange(at time: Double, on beats: [Double]) -> Int? {
        guard let first = beats.first, let last = beats.last, beats.count > 1,
            let next = next(after: time)
        else { return nil }
        let change = changes[next].time
        let spacing = (last - first) / Double(beats.count - 1)
        guard
            let onBeat = beats.indices.min(by: {
                abs(beats[$0] - change) < abs(beats[$1] - change)
            }),
            abs(beats[onBeat] - change) <= spacing
        else { return nil }
        let count = onBeat - (beats.lastIndex { $0 <= time } ?? 0)
        return count > 0 ? count : nil
    }

    /// The chords from `start` until `end`: the one sounding at `start`,
    /// if any, then each change before `end`, as a lyric line's are
    /// written over it. A change within half a second of `start` leads
    /// instead: the line is sung from a pickup into it, as a lyric's time
    /// marks its first word.
    public func chords(from start: Double, until end: Double) -> [Chord] {
        let within = changes.filter { $0.time > start && $0.time < end }
        let isPickup = within.first.map { $0.time - start <= 0.5 } ?? false
        let sounding = isPickup ? [] : index(at: start).map { [changes[$0].chord] } ?? []
        return sounding + within.map(\.chord)
    }

    /// When the change at `index` ends: the next one's start, or `songEnd`.
    public func end(of index: Int, songEnd: Double) -> Double {
        changes.indices.contains(index + 1) ? changes[index + 1].time : songEnd
    }

    /// Names the chord at `index` again.
    public mutating func rename(_ index: Int, to chord: Chord) {
        guard changes.indices.contains(index) else { return }
        changes[index].chord = chord
        changes = Self.tidy(changes)
        source = source.changed
    }

    /// Removes the change at `index`: the chord before it lasts longer,
    /// and the one after it goes too when it repeated the chord before.
    public mutating func remove(_ index: Int) {
        guard changes.indices.contains(index) else { return }
        changes.remove(at: index)
        changes = Self.tidy(changes)
        source = source.changed
    }

    /// What an edit changed: the changes it brought and those it took,
    /// which ``undo(_:)`` takes out and puts back.
    public struct Edit: Equatable, Sendable {
        /// The changes the edit brought.
        public let brought: [Change]
        /// The changes the edit took, merged away included.
        public let took: [Change]

        /// What changed from `before` to `after`. Only
        /// ``ChordTimeline/edit(_:)`` calls it, from what that timeline held
        /// before the change, so a timeline assigned whole inside `edit`
        /// is measured against what was there: a correction is measured on
        /// the chords read (`JournalRead.correct(_:)`), not on the none
        /// seen before a read.
        init(from before: [Change], to after: [Change]) {
            brought = after.filter { !before.contains($0) }
            took = before.filter { !after.contains($0) }
        }

        /// Whether the edit changed nothing.
        public var isEmpty: Bool { brought.isEmpty && took.isEmpty }
    }

    /// Makes `change` and returns what it changed, measured before and
    /// after it here, so ``undo(_:)`` takes out only that: an Edit
    /// measured from other changes, as from chords not yet read, would
    /// take out more.
    public mutating func edit(_ change: (inout Self) -> Void) -> Edit {
        let before = changes
        change(&self)
        return Edit(from: before, to: changes)
    }

    /// Undoes `edit` among the changes made since, without undoing them:
    /// takes out what it brought, where still here, and puts back what it
    /// took, a change made since at the same time staying.
    public mutating func undo(_ edit: Edit) {
        changes = Self.tidy(changes.filter { !edit.brought.contains($0) } + edit.took)
        source = source.changed
    }

    /// Starts `chord` at `time`, splitting the chord sounding then; at the
    /// same moment as a change (within a twentieth of a second), renames it.
    public mutating func add(_ chord: Chord, at time: Double) {
        if let same = changes.firstIndex(where: { abs($0.time - time) < 0.05 }) {
            changes[same].chord = chord
        } else {
            changes.append(Change(time: max(time, 0), chord: chord))
        }
        changes = Self.tidy(changes)
        source = source.changed
    }

    /// By time, one at a time, the first given of those at one time, with
    /// a change to the chord already sounding dropped.
    private static func tidy(_ changes: [Change]) -> [Change] {
        var kept: [Change] = []
        let byTime = changes.enumerated().sorted {
            ($0.element.time, $0.offset) < ($1.element.time, $1.offset)
        }
        for change in byTime.map(\.element)
        where kept.last?.time != change.time && kept.last?.chord != change.chord {
            kept.append(change)
        }
        return kept
    }
}

extension ChordTimeline {
    /// The name of the one kind of section `chord` sounds in, every time
    /// it sounds: "Verse" when C comes only in the verses, for "the verse
    /// borrows C". Each time counts in the section it sounds in
    /// (``section(of:in:)``). Nil when the chord sounds in sections of two
    /// names, outside them all, or never.
    public func onlySection(of chord: Chord, in sections: SongSections) -> String? {
        let kept = Self.kept(sections)
        let names = Set(
            changes.indices.filter { changes[$0].chord == chord }.map {
                section(of: $0, in: kept)
            })
        guard names.count == 1, let only = names.first else { return nil }
        return only
    }

    /// The chords that sound in the sections called `name`, each once, in
    /// the order each first sounds there.
    public func chords(inSection name: String, of sections: SongSections) -> [Chord] {
        let kept = Self.kept(sections)
        var chords: [Chord] = []
        for change in changes.indices.filter({ section(of: $0, in: kept) == name })
            .map({ changes[$0] }) where !chords.contains(change.chord)
        {
            chords.append(change.chord)
        }
        return chords
    }

    /// The sections the person kept: only those name a chord's place, as a
    /// guess isn't named as fact.
    private static func kept(_ sections: SongSections) -> SongSections {
        SongSections(sections.all.filter(\.isConfirmed))
    }

    /// The name of the section of the song's form the change at `index`
    /// sounds in, of `kept` (``SongSections/formSection(at:)``): where its
    /// middle falls, so a chord found a moment before its section starts
    /// is still in it, and the last change, with no next to end it, where
    /// it starts. A part marked inside a section is in the section, so a
    /// chord in a chorus's hard bar is a chorus chord.
    private func section(of index: Int, in kept: SongSections) -> String? {
        let middle = (changes[index].time + end(of: index, songEnd: changes[index].time)) / 2
        return kept.formSection(at: middle)?.name
    }
}
