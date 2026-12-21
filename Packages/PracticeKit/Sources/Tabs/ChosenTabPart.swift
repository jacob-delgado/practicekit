import Foundation
import Library

/// The part of the song's tab chosen to show, kept beside the song in
/// `tab.json` with the tab it was chosen from: a tab adopted since shows
/// its first part. The journal keeps the tab itself (``AdoptedTab``).
public struct ChosenTabPart: Equatable, Sendable, Codable {
    /// The tab the part was chosen from, by its identity.
    public var tabID: UUID
    /// The part, by its position in the file.
    public var part: Int

    /// Part `part` of the tab `tabID`.
    public init(_ part: Int, of tabID: UUID) {
        self.tabID = tabID
        self.part = part
    }

    /// The file the choice is kept in, beside the song in `songFolder`.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "tab.json")
    }

    /// The choice kept beside the song, or nil when none was. A damaged
    /// file is set aside (``SongFile/read(_:from:decoder:)``).
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> ChosenTabPart? {
        try SongFile.read(ChosenTabPart.self, from: url(in: songFolder))
    }

    /// Saves the choice beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }

    /// The part shown of the tab `id`: the one chosen, if chosen from it,
    /// else the first.
    public func part(of id: UUID) -> Int { id == tabID ? part : 0 }
}
