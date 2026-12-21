import Foundation
import PracticeVocabulary
import Theory

/// A song's chords in time: each starts at its time and lasts until the
/// next. A first draft comes from the sound; the person corrects it. Kept
/// in `chord-timeline.json` beside the song.
public struct ChordTimeline: Equatable, Sendable, Codable {
    /// One chord and when it starts.
    public struct Change: Equatable, Sendable, Codable {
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

    /// The changes, by time.
    public private(set) var changes: [Change] = []
    /// Whether the person has corrected it, so a new draft doesn't replace
    /// their work without asking.
    public private(set) var isCorrected = false

    /// The changes given, by time; a draft unless `isCorrected`.
    public init(changes: [Change] = [], isCorrected: Bool = false) {
        self.changes = Self.tidy(changes)
        self.isCorrected = isCorrected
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
        isCorrected = true
    }

    /// Removes the change at `index`: the chord before it lasts longer.
    /// Returns what went, for `putBack(_:)`: the change, and the one after
    /// it when that repeated the chord before and so merged away.
    @discardableResult
    public mutating func remove(_ index: Int) -> [Change] {
        guard changes.indices.contains(index) else { return [] }
        let before = changes
        changes.remove(at: index)
        changes = Self.tidy(changes)
        isCorrected = true
        return before.filter { !changes.contains($0) }
    }

    /// Puts back changes `remove(_:)` took, among the changes made since:
    /// undoing a removal without undoing what came after it.
    public mutating func putBack(_ removed: [Change]) {
        changes = Self.tidy(changes + removed)
        isCorrected = true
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
        isCorrected = true
    }

    /// By time, with a change to the chord already sounding dropped.
    private static func tidy(_ changes: [Change]) -> [Change] {
        var kept: [Change] = []
        for change in changes.sorted(by: { $0.time < $1.time })
        where kept.last?.chord != change.chord {
            kept.append(change)
        }
        return kept
    }

    /// The file the chords found are kept in, beside the song in
    /// `songFolder`.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "chord-timeline.json")
    }

    /// The timeline saved beside the song, or nil when there is none.
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> ChordTimeline? {
        try SongFile.read(ChordTimeline.self, from: url(in: songFolder))
    }

    /// Saves the timeline beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }

    /// Removes the timeline saved beside the song, if any.
    public static func remove(from songFolder: URL) throws {
        let file = url(in: songFolder)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        try FileManager.default.removeItem(at: file)
    }
}

extension ChordTimeline {
    /// The name of the one kind of section `chord` sounds in, every time
    /// it sounds: "Verse" when C comes only in the verses, for "the verse
    /// borrows C". Each time counts in the section it sounds in
    /// (``section(of:in:)``). Nil when the chord sounds in sections of two
    /// names, outside them all, or never.
    public func onlySection(of chord: Chord, in sections: SongSections) -> String? {
        let names = Set(
            changes.indices.filter { changes[$0].chord == chord }.map {
                section(of: $0, in: sections)
            })
        guard names.count == 1, let only = names.first else { return nil }
        return only
    }

    /// The chords that sound in the sections called `name`, each once, in
    /// the order each first sounds there.
    public func chords(inSection name: String, of sections: SongSections) -> [Chord] {
        var chords: [Chord] = []
        for change in changes.indices.filter({ section(of: $0, in: sections) == name })
            .map({ changes[$0] }) where !chords.contains(change.chord)
        {
            chords.append(change.chord)
        }
        return chords
    }

    /// The name of the section the change at `index` sounds in: where its
    /// middle falls, so a chord found a moment before its section starts
    /// is still in it, and the last change, with no next to end it, where
    /// it starts. Only a section the person kept counts, as a guess isn't
    /// named as fact; of two there, the later, as the player names it.
    private func section(of index: Int, in sections: SongSections) -> String? {
        let middle = (changes[index].time + end(of: index, songEnd: changes[index].time)) / 2
        return sections.all.last { $0.isConfirmed && $0.range.contains(middle) }?.name
    }
}
