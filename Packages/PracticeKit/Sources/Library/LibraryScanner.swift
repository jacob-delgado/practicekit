import Foundation

/// One song in the library: a folder holding its stems, mixes and info.
public struct Song: Equatable, Sendable, Identifiable {
    /// The song's folder name, which is its title.
    public let name: String
    /// The folder, relative to the library root; unique, so it is the identity.
    public let relativePath: String
    /// The song's folder.
    public let folder: URL
    /// The stems, or nil when they were deleted or never finished separating.
    public let stems: StemFiles?
    /// What analysis has learned about the song.
    public let info: SongInfo

    /// The identity: the folder relative to the library root.
    public var id: String { relativePath }

    /// Whether the player can open the song: it needs all four stems.
    public var isPlayable: Bool { stems != nil }
}

/// Finds the songs in a library folder.
///
/// A song is any folder holding a `stems` or `mixes` folder or an
/// `info.json`, at any depth, which is the layout `make_practice_tracks.py`
/// writes. Hidden folders (the scratch space of an interrupted separation or
/// render) are never songs and are not searched.
public enum LibraryScanner {
    /// Every song in the library, sorted by name. A library folder that does
    /// not exist yet is empty.
    public static func songs(
        in location: LibraryLocation, fileManager: FileManager = .default
    ) throws -> [Song] {
        guard fileManager.fileExists(atPath: location.folder.path(percentEncoded: false)) else {
            return []
        }
        return try songFolders(under: location.folder, fileManager: fileManager)
            .map { song(at: $0, root: location.folder, fileManager: fileManager) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static let markers = ["stems", "mixes", "info.json"]

    private static func songFolders(under folder: URL, fileManager: FileManager) throws -> [URL] {
        let children = try fileManager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles])
        let names = Set(children.map(\.lastPathComponent))
        if !names.isDisjoint(with: markers) { return [folder] }
        return try children.filter(isDirectory).flatMap {
            try songFolders(under: $0, fileManager: fileManager)
        }
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    private static func song(at folder: URL, root: URL, fileManager: FileManager) -> Song {
        let rootPath = root.standardizedFileURL.path(percentEncoded: false)
        let path = folder.standardizedFileURL.path(percentEncoded: false)
        let relative = String(path.dropFirst(rootPath.count)).trimmingCharacters(
            in: CharacterSet(charactersIn: "/"))
        return Song(
            name: folder.lastPathComponent,
            relativePath: relative,
            folder: folder,
            stems: StemFiles.find(in: folder.appending(path: "stems"), fileManager: fileManager),
            info: SongInfo.load(from: folder.appending(path: "info.json")))
    }
}
