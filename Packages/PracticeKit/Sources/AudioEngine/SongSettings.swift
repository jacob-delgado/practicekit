import Foundation
import Library

/// How a song was last set up in the player: each stem's fader strip, the
/// speed, the key and tuning correction. Kept beside the song in
/// `practice.json`, so reopening it restores "no guitar, 75%" without
/// rebuilding it (#29).
public struct SongSettings: Equatable, Sendable, Codable {
    /// Each stem's strip, by stem name.
    public var strips: [String: StemSettings] = [:]
    /// The playback speed; 1 is as recorded.
    public var speed = 1.0
    /// The key change in semitones.
    public var keyShift = 0
    /// Whether the recording's tuning is corrected to A440.
    public var correctsTuning = true

    /// The defaults: everything as recorded.
    public init() {}

    /// The settings of `mix` and the rest.
    public init(mix: MixSettings, speed: Double, keyShift: Int, correctsTuning: Bool) {
        strips = Dictionary(uniqueKeysWithValues: Stem.allCases.map { ($0.rawValue, mix[$0]) })
        self.speed = speed
        self.keyShift = keyShift
        self.correctsTuning = correctsTuning
    }

    /// The strips applied to `mix`, keeping its stored gain.
    public func apply(to mix: MixSettings) -> MixSettings {
        var result = mix
        for stem in Stem.allCases {
            if let strip = strips[stem.rawValue] { result[stem] = strip }
        }
        return result
    }

    /// The file in a song's folder.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "practice.json")
    }

    /// The settings saved for the song in `songFolder`; the defaults when
    /// none were saved or the file cannot be read.
    public static func load(from songFolder: URL) -> SongSettings {
        guard let data = try? Data(contentsOf: url(in: songFolder)),
            let settings = try? JSONDecoder().decode(SongSettings.self, from: data)
        else { return SongSettings() }
        return settings
    }

    /// Saves the settings beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }
}
