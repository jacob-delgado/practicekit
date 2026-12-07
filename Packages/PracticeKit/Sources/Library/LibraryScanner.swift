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
    /// The album or song artwork saved beside the song, if it had any.
    public let coverArt: URL?

    /// The identity: the folder relative to the library root.
    public var id: String { relativePath }

    /// Whether the player can open the song: it needs all four stems.
    public var isPlayable: Bool { stems != nil }

    /// A song made of its parts, taken as given: nothing is read or
    /// checked. The scanner's songs keep their stems in `folder`; these
    /// `stems` may be anywhere, or files that don't exist.
    public init(
        name: String, relativePath: String, folder: URL, stems: StemFiles?, info: SongInfo,
        coverArt: URL?
    ) {
        self.name = name
        self.relativePath = relativePath
        self.folder = folder
        self.stems = stems
        self.info = info
        self.coverArt = coverArt
    }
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

    /// Whether `url` is a folder. One gone since its folder was listed, or
    /// whose kind can't be read, is no song folder to show.
    private static func isDirectory(_ url: URL) -> Bool {
        do {
            return try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
        } catch {
            return false
        }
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
            info: SongInfo.load(from: folder.appending(path: "info.json")),
            coverArt: CoverArt.names.map { folder.appending(path: $0) }.first {
                fileManager.fileExists(atPath: $0.path(percentEncoded: false))
            })
    }
}

/// Where a song's artwork is kept: `cover.jpg` or `cover.png` in its folder.
public enum CoverArt {
    /// The file names artwork is saved under, in the order they are looked for.
    public static let names = ["cover.jpg", "cover.png"]

    /// The file name for artwork `data`: PNG if it starts with PNG's
    /// signature, JPEG otherwise (the format nearly all embedded art uses).
    public static func fileName(for data: Data) -> String {
        data.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? "cover.png" : "cover.jpg"
    }
}
