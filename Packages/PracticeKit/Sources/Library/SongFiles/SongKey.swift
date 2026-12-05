import Foundation

/// A guess at a song's key from its sound, kept beside it in `key.json` so
/// Theory and Cards can list the person's songs in a key. Worked out again
/// from the stems whenever it is missing, so it is not backed up.
public struct SongKey: Codable, Equatable, Sendable {
    /// The tonic: 0 is C, 1 C sharp, up to 11, B.
    public let tonic: Int
    /// Whether the key is minor.
    public let isMinor: Bool

    /// The key on `tonic`, major or minor.
    public init(tonic: Int, isMinor: Bool) {
        self.tonic = ((tonic % 12) + 12) % 12
        self.isMinor = isMinor
    }

    /// The major key it shares a place with on the circle of fifths: itself,
    /// or for a minor key its relative major, three semitones up.
    public var circleTonic: Int { isMinor ? (tonic + 3) % 12 : tonic }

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
