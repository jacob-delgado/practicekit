import Foundation
import Theory

/// A song's key, kept beside it in `key.json`: the key heard in its sound,
/// major or minor, and the home and mode the person chose, when they have.
/// Theory and Cards list the person's songs by it. Backed up for the
/// chosen key, which is the person's work; the heard one is worked out
/// again from the stems.
public struct SongKey: Equatable, Sendable {
    /// The key heard in the song's sound, major or minor.
    public var heard: ModalScale?
    /// The home and mode the person chose.
    public var chosen: ModalScale?

    /// A key heard as `heard`, and chosen as `chosen`.
    public init(heard: ModalScale?, chosen: ModalScale? = nil) {
        self.heard = heard
        self.chosen = chosen
    }

    /// The key the person chose, or else the likeliest from the song's
    /// chords and the key heard: the chords `typed` for the drill, or
    /// those `found` in the song when none are typed.
    public func likely(typed: [Chord], found: [Chord]) -> ModalScale? {
        chosen ?? ModalScale.likely(for: typed.isEmpty ? found : typed, heard: heard)
    }

    /// The likely key of the song in `songFolder`, from its key file and
    /// its chords typed or found; nil when there is nothing to go on.
    public static func likely(forSongIn songFolder: URL) -> ModalScale? {
        (load(from: songFolder) ?? SongKey(heard: nil)).likely(
            typed: SongChords.load(from: songFolder).progression,
            found: ChordTimeline.load(from: songFolder)?.changes.map(\.chord) ?? [])
    }

    /// The file in a song's folder.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "key.json")
    }

    /// The key saved for the song in `songFolder`, if it was worked out.
    public static func load(from songFolder: URL) -> SongKey? {
        guard let data = try? Data(contentsOf: url(in: songFolder)) else { return nil }
        return try? JSONDecoder().decode(SongKey.self, from: data)
    }

    /// Saves the key beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        try JSONEncoder().encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }
}

extension SongKey: Codable {
    /// A scale as written: its home, 0 for C to 11 for B, and its mode.
    private struct Written: Codable {
        let home: Int
        let mode: Mode

        init(_ scale: ModalScale) {
            home = scale.home.value
            mode = scale.mode
        }

        var scale: ModalScale { ModalScale(home: PitchClass(home), mode: mode) }
    }

    private enum CodingKeys: String, CodingKey {
        case heard, chosen
    }

    /// Reads the heard and chosen keys, either missing.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        heard = try container.decodeIfPresent(Written.self, forKey: .heard)?.scale
        chosen = try container.decodeIfPresent(Written.self, forKey: .chosen)?.scale
    }

    /// Writes the heard and chosen keys, each when there is one.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(heard.map(Written.init), forKey: .heard)
        try container.encodeIfPresent(chosen.map(Written.init), forKey: .chosen)
    }
}
