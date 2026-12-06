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

    /// Reads `info.json`, for the library's list of songs. A missing,
    /// unreadable or damaged file means nothing is known yet, so the song is
    /// analyzed again rather than failing to load, and the file is left as
    /// it is.
    public static func load(from url: URL) -> SongInfo {
        guard let stored = SongFile.peek(Stored.self, from: url) else { return SongInfo() }
        return SongInfo(
            tempoBPM: stored.bpm, tuningOffset: stored.tuning.map(Semitones.init),
            title: stored.title, artist: stored.artist, album: stored.album)
    }

    /// Writes the tempo and tuning into `info.json`, creating it and its
    /// folder if needed and keeping any other keys already there (the Python
    /// script stored more than these). The file is replaced atomically. A
    /// file that can't be read stops the save, so its other keys aren't lost;
    /// a damaged one is set aside beside the song and the info starts afresh.
    public func save(to url: URL) throws {
        var stored: [String: Any] = [:]
        do {
            stored = try SongFile.read(from: url, parse: Self.keys) ?? [:]
        } catch SongFile.Failure.damaged {
            // Kept beside the song as info.damaged.json: nothing it held is lost.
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

    /// Every key in `data`, a JSON object.
    private static func keys(in data: Data) throws -> [String: Any] {
        guard let keys = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return keys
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
