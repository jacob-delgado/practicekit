import Foundation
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
    public mutating func remove(_ index: Int) {
        guard changes.indices.contains(index) else { return }
        changes.remove(at: index)
        changes = Self.tidy(changes)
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

    static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "chord-timeline.json")
    }

    /// The timeline saved beside the song, or nil when there is none.
    public static func load(from songFolder: URL) -> ChordTimeline? {
        guard let data = try? Data(contentsOf: url(in: songFolder)) else { return nil }
        return try? JSONDecoder().decode(ChordTimeline.self, from: data)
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
