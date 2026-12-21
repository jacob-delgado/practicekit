import Foundation
import Theory

/// The way chosen to play each of a song's chords, kept in `chords.json`
/// beside the song, the same for everyone: the journal keeps the chords
/// themselves (``SongChords``), and this file only how each is played.
public struct ChosenChordShapes: Equatable, Sendable, Codable {
    /// A ``Voicing/id`` by chord symbol.
    public private(set) var chosen: [String: String]

    /// `chosen`, a ``Voicing/id`` by chord symbol.
    public init(_ chosen: [String: String] = [:]) {
        self.chosen = chosen
    }

    /// The file the shapes are kept in, beside the song in `songFolder`.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "chords.json")
    }

    /// The shapes chosen beside the song, or none.
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> ChosenChordShapes {
        guard let shapes = try SongFile.read(ChosenChordShapes.self, from: url(in: songFolder))
        else { return ChosenChordShapes() }
        // A shape chosen under an older spelling ("A♭m") belongs to the
        // chord as it is spelled now ("G♯m").
        return ChosenChordShapes(
            Dictionary(
                shapes.chosen.map { (Chord(symbol: $0.key)?.symbol ?? $0.key, $0.value) },
                uniquingKeysWith: { first, _ in first }))
    }

    /// Saves the shapes beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }
}
