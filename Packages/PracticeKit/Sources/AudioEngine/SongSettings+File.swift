import Foundation
import Library
import PracticeVocabulary
import Theory

/// A song's settings, kept beside it in `practice.json`.
extension SongSettings {
    /// The file in a song's folder.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "practice.json")
    }

    /// The settings saved for the song in `songFolder`; the defaults when
    /// none were saved. A damaged file is set aside
    /// (``SongFile/read(_:from:decoder:)``).
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> SongSettings {
        try SongFile.read(SavedSettings.self, from: url(in: songFolder))?.settings
            ?? SongSettings()
    }

    /// The settings saved for the song in `songFolder`, for a list of
    /// songs: nil when none were saved or they can't be read, a damaged
    /// file left where it is (``SongFile/peek(_:from:decoder:)``).
    public static func peek(in songFolder: URL) -> SongSettings? {
        SongFile.peek(SavedSettings.self, from: url(in: songFolder))?.settings
    }

    /// Saves the settings beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(SavedSettings(self)).write(
            to: Self.url(in: songFolder), options: .atomic)
    }
}

/// The settings as `practice.json` keeps them.
private struct SavedSettings: Codable {
    let settings: SongSettings

    init(_ settings: SongSettings) {
        self.settings = settings
    }

    /// The click is kept as the volume it plays at (0 off) and the level
    /// it plays at when on, which a file from before the level was kept
    /// doesn't have.
    private enum CodingKeys: String, CodingKey {
        case strips, speed, keyShift, correctsTuning, clickVolume, clickLevel, beatsPerBar
        case accentOffset
    }

    /// Reads what was saved, taking the default for anything a file from an
    /// earlier version doesn't have, so a new setting never loses the rest.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        var settings = SongSettings()
        let strips =
            try values.decodeIfPresent([String: StemSettings].self, forKey: .strips) ?? [:]
        settings.strips = Dictionary(
            uniqueKeysWithValues: strips.compactMap { name, strip in
                Stem(rawValue: name).map { ($0, strip) }
            })
        let saved = try values.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        let range = SongSettings.speedRange
        settings.speed = min(max(saved, range.lowerBound), range.upperBound)
        settings.keyShift = try values.decodeIfPresent(KeyShift.self, forKey: .keyShift) ?? .none
        settings.correctsTuning =
            try values.decodeIfPresent(Bool.self, forKey: .correctsTuning) ?? true
        settings.click = SongClickSetting(
            volume: try values.decodeIfPresent(Float.self, forKey: .clickVolume) ?? 0)
        if let level = try values.decodeIfPresent(Float.self, forKey: .clickLevel) {
            settings.click.level = level
        }
        settings.beatsPerBar = try values.decodeIfPresent(Int.self, forKey: .beatsPerBar) ?? 4
        settings.accentOffset = try values.decodeIfPresent(Int.self, forKey: .accentOffset) ?? 0
        self.settings = settings
    }

    /// Writes what ``init(from:)`` reads.
    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        let strips = Dictionary(
            uniqueKeysWithValues: settings.strips.map { ($0.key.rawValue, $0.value) })
        try values.encode(strips, forKey: .strips)
        try values.encode(settings.speed, forKey: .speed)
        try values.encode(settings.keyShift, forKey: .keyShift)
        try values.encode(settings.correctsTuning, forKey: .correctsTuning)
        try values.encode(settings.click.volume, forKey: .clickVolume)
        try values.encode(settings.click.level, forKey: .clickLevel)
        try values.encode(settings.beatsPerBar, forKey: .beatsPerBar)
        try values.encode(settings.accentOffset, forKey: .accentOffset)
    }
}
