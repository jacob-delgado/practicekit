import Foundation
import Theory

/// A song's chords as the person entered them, in the order they come,
/// and the way they chose to play each one. Kept in `chords.json` beside
/// the song, so the choice is the song's, not one session's.
public struct SongChords: Equatable, Sendable, Codable {
    /// The chords in the order they are played, repeats included: the
    /// changes between neighbors are what the drill practices.
    public private(set) var progression: [Chord] = []
    /// The chosen way to play each chord: a ``Voicing/id`` by chord symbol.
    public private(set) var chosen: [String: String] = [:]

    /// No chords yet.
    public init() {}

    /// Each chord once, in the order it first comes.
    public var chords: [Chord] {
        var seen = Set<Chord>()
        return progression.filter { seen.insert($0).inserted }
    }

    /// Adds `chord` to the end of the progression.
    public mutating func append(_ chord: Chord) {
        progression.append(chord)
    }

    /// Removes the chord at `index`; a chord no longer in the song forgets
    /// its chosen shape.
    public mutating func remove(at index: Int) {
        guard progression.indices.contains(index) else { return }
        let chord = progression.remove(at: index)
        if !progression.contains(chord) { chosen[chord.symbol] = nil }
    }

    /// Replaces the progression; chords still in it keep their shapes.
    public mutating func setProgression(_ chords: [Chord]) {
        progression = chords
        let symbols = Set(chords.map(\.symbol))
        chosen = chosen.filter { symbols.contains($0.key) }
    }

    /// Plays `chord` with the way named `voicingID`.
    public mutating func choose(_ voicingID: String, for chord: Chord) {
        chosen[chord.symbol] = voicingID
    }

    /// The way chosen for `chord`, or its easiest way if none was chosen.
    public func voicing(for chord: Chord) -> Voicing? {
        let ways = ChordShapes.ways(toPlay: chord)
        return ways.first { $0.id == chosen[chord.symbol] } ?? ways.first
    }

    static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "chords.json")
    }

    /// The chords saved beside the song, or none.
    public static func load(from songFolder: URL) -> SongChords {
        guard let data = try? Data(contentsOf: url(in: songFolder)),
            var chords = try? JSONDecoder().decode(SongChords.self, from: data)
        else { return SongChords() }
        // Shapes chosen under an older spelling ("A♭m") belong to the chord
        // as it is spelled now ("G♯m").
        chords.chosen = Dictionary(
            chords.chosen.map { (Chord(symbol: $0.key)?.symbol ?? $0.key, $0.value) },
            uniquingKeysWith: { first, _ in first })
        return chords
    }

    /// Saves the chords beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }
}
