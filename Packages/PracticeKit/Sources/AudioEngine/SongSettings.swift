import Foundation
import Library
import Theory

/// How a song was last set up in the player: each stem's fader strip, the
/// speed, the key and tuning correction. Kept beside the song in
/// `practice.json`, so reopening it restores "no guitar, 75%" without
/// rebuilding it (#29).
public struct SongSettings: Equatable, Sendable, Codable {
    /// Each stem's strip, by stem name.
    public var strips: [String: StemSettings] = [:]
    /// The playback speed; 1 is as recorded.
    public var speed = 1.0
    /// How far the song is moved from its recorded key.
    public var keyShift = KeyShift.none
    /// Whether the recording's tuning is corrected to A440.
    public var correctsTuning = true
    /// The click on the song's own beats: 0 is off, 1 full.
    public var clickVolume: Float = 0
    /// Beats in a bar, so the click accents the first: 3 for a waltz.
    public var beatsPerBar = 4
    /// How many clicks after the first played the accent falls, so it
    /// lands on each bar's first beat (Move Accent).
    public var accentOffset = 0

    /// The speeds the player's slider offers, down to a quarter for a fast
    /// passage learned note by note; a saved speed outside them (a
    /// hand-edited or damaged file) reads as the nearest.
    public static let speedRange = 0.25...1.25

    /// The defaults: everything as recorded.
    public init() {}

    /// The settings of `mix` and the rest.
    public init(
        mix: MixSettings, speed: Double, keyShift: KeyShift, correctsTuning: Bool,
        clickVolume: Float = 0, beatsPerBar: Int = 4, accentOffset: Int = 0
    ) {
        strips = Dictionary(uniqueKeysWithValues: Stem.allCases.map { ($0.rawValue, mix[$0]) })
        self.speed = speed
        self.keyShift = keyShift
        self.correctsTuning = correctsTuning
        self.clickVolume = clickVolume
        self.beatsPerBar = beatsPerBar
        self.accentOffset = accentOffset
    }

    private enum CodingKeys: String, CodingKey {
        case strips, speed, keyShift, correctsTuning, clickVolume, beatsPerBar, accentOffset
    }

    /// Reads what was saved, taking the default for anything a file from an
    /// earlier version doesn't have, so a new setting never loses the rest.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        strips = try values.decodeIfPresent([String: StemSettings].self, forKey: .strips) ?? [:]
        let saved = try values.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        speed = min(max(saved, Self.speedRange.lowerBound), Self.speedRange.upperBound)
        keyShift = try values.decodeIfPresent(KeyShift.self, forKey: .keyShift) ?? .none
        correctsTuning = try values.decodeIfPresent(Bool.self, forKey: .correctsTuning) ?? true
        clickVolume = try values.decodeIfPresent(Float.self, forKey: .clickVolume) ?? 0
        beatsPerBar = try values.decodeIfPresent(Int.self, forKey: .beatsPerBar) ?? 4
        accentOffset = try values.decodeIfPresent(Int.self, forKey: .accentOffset) ?? 0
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
    /// none were saved. A damaged file is set aside
    /// (``SongFile/read(_:from:decoder:)``).
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> SongSettings {
        try SongFile.read(SongSettings.self, from: url(in: songFolder)) ?? SongSettings()
    }

    /// Saves the settings beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }
}
