import Foundation
import Library

/// A song's tab: the file imported (kept beside the song, as it came), the
/// part chosen from it, and where bar 1 starts in the recording. Kept in
/// `tab.json` beside the song.
public struct SongTab: Equatable, Sendable, Codable {
    /// The tab file's name beside the song: "tab.gp", "tab.musicxml".
    public var fileName: String
    /// Which of its parts, by position.
    public var part: Int
    /// Where bar 1 starts in the recording, in seconds.
    public var start: Double
    /// The song's beats to each of the tab's quarter notes: 1, or 2 when
    /// the beats found run twice as fast, 0.5 when half as fast.
    public var beatsPerQuarter: Double

    /// A tab from `fileName`, part `part`, bar 1 at `start`.
    public init(fileName: String, part: Int = 0, start: Double = 0, beatsPerQuarter: Double = 1) {
        self.fileName = fileName
        self.part = part
        self.start = start
        self.beatsPerQuarter = beatsPerQuarter
    }

    private static let settingsName = "tab.json"

    /// The file the tab's setting is kept in, beside the song in
    /// `songFolder`.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: settingsName)
    }

    /// Keeps the tab file `data`, named `original`, beside the song, and
    /// returns its setting (not yet saved), reading it first so a file
    /// that isn't a tab is never kept.
    public static func adopt(
        _ data: Data, named original: String, in songFolder: URL
    ) throws
        -> (SongTab, [Tab])
    {
        let tabs = try TabFile.tabs(in: data, named: original)
        let kind = (original as NSString).pathExtension.lowercased()
        let fileName = "tab." + kind
        try removeFiles(in: songFolder)
        try data.write(to: songFolder.appending(path: fileName), options: .atomic)
        return (SongTab(fileName: fileName), tabs)
    }

    /// The song's tab setting, or nil when it has no tab. A damaged setting
    /// is set aside (``SongFile/read(_:from:decoder:)``); one naming a file
    /// that isn't the song's tab is none.
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> SongTab? {
        guard
            let setting = try SongFile.read(
                SongTab.self, from: songFolder.appending(path: settingsName)),
            setting.fileName.hasPrefix("tab."), !setting.fileName.contains("/")
        else { return nil }
        return setting
    }

    /// The tab file's parts.
    public func tabs(in songFolder: URL) throws -> [Tab] {
        let data = try Data(contentsOf: songFolder.appending(path: fileName))
        return try TabFile.tabs(in: data, named: fileName)
    }

    /// Saves the setting beside the song.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(
            to: songFolder.appending(path: Self.settingsName), options: .atomic)
    }

    /// Removes the song's tab: its file and setting.
    public static func remove(from songFolder: URL) throws {
        try removeFiles(in: songFolder)
        let settings = songFolder.appending(path: settingsName)
        if FileManager.default.fileExists(atPath: settings.path) {
            try FileManager.default.removeItem(at: settings)
        }
    }

    private static func removeFiles(in songFolder: URL) throws {
        for kind in TabFile.extensions {
            let file = songFolder.appending(path: "tab." + kind)
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
        }
    }
}
