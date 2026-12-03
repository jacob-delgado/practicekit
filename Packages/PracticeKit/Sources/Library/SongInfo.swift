import Audio
import Foundation

/// What analysis has learned about a song, cached in its `info.json`.
public struct SongInfo: Equatable, Sendable {
    /// The detected tempo in beats per minute, if analyzed.
    public let tempoBPM: Double?
    /// How far the recording sits from A440; positive is sharp.
    public let tuningOffset: Semitones?

    /// Info with the given values; nothing known by default.
    public init(tempoBPM: Double? = nil, tuningOffset: Semitones? = nil) {
        self.tempoBPM = tempoBPM
        self.tuningOffset = tuningOffset
    }

    /// Reads `info.json`. A missing or unreadable file means nothing is known
    /// yet, so the song is analyzed again rather than failing to load.
    public static func load(from url: URL) -> SongInfo {
        guard let data = try? Data(contentsOf: url),
            let stored = try? JSONDecoder().decode(Stored.self, from: data)
        else { return SongInfo() }
        return SongInfo(tempoBPM: stored.bpm, tuningOffset: stored.tuning.map(Semitones.init))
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
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONSerialization.data(
            withJSONObject: stored, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    /// The keys `make_practice_tracks.py` writes.
    private struct Stored: Decodable {
        let bpm: Double?
        let tuning: Double?
    }
}
