import Audio
import Foundation

/// What analysis has learned about a song, and what its file said about
/// itself, cached in its `info.json`.
public struct SongInfo: Equatable, Sendable {
    /// The detected tempo in beats per minute, if analyzed.
    public let tempoBPM: Double?
    /// How far the recording sits from A440; positive is sharp.
    public let tuningOffset: Semitones?
    /// The title tag of the file it was imported from.
    public let title: String?
    /// The artist tag.
    public let artist: String?
    /// The album tag.
    public let album: String?

    /// Info with the given values; nothing known by default.
    public init(
        tempoBPM: Double? = nil, tuningOffset: Semitones? = nil, title: String? = nil,
        artist: String? = nil, album: String? = nil
    ) {
        self.tempoBPM = tempoBPM
        self.tuningOffset = tuningOffset
        self.title = title
        self.artist = artist
        self.album = album
    }

    /// Reads `info.json`. A missing or unreadable file means nothing is known
    /// yet, so the song is analyzed again rather than failing to load.
    public static func load(from url: URL) -> SongInfo {
        guard let data = try? Data(contentsOf: url),
            let stored = try? JSONDecoder().decode(Stored.self, from: data)
        else { return SongInfo() }
        return SongInfo(
            tempoBPM: stored.bpm, tuningOffset: stored.tuning.map(Semitones.init),
            title: stored.title, artist: stored.artist, album: stored.album)
    }

    /// Writes the tempo and tuning into `info.json`, creating it and its
    /// folder if needed and keeping any other keys already there (the Python
    /// script stored more than these). The file is replaced atomically.
    public func save(to url: URL) throws {
        var stored: [String: Any] = [:]
        if let data = try? Data(contentsOf: url),
            let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
            stored = existing
        }
        stored["bpm"] = tempoBPM
        stored["tuning"] = tuningOffset?.value
        stored["title"] = title
        stored["artist"] = artist
        stored["album"] = album
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONSerialization.data(
            withJSONObject: stored, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    /// The keys `make_practice_tracks.py` writes, and the tags the app adds.
    private struct Stored: Decodable {
        let bpm: Double?
        let tuning: Double?
        let title: String?
        let artist: String?
        let album: String?
    }
}
