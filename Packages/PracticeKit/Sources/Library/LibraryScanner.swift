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

    /// The library's folder, which `folder` sits in at `relativePath`.
    public var libraryFolder: URL {
        var library = folder
        for _ in relativePath.split(separator: "/") { library.deleteLastPathComponent() }
        return library
    }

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
    /// The songs of the library, and the folders in it that couldn't be
    /// opened, whose songs aren't listed.
    public struct Scan: Equatable, Sendable {
        /// Every song found, sorted by name.
        public let songs: [Song]
        /// The folders that couldn't be opened, relative to the library,
        /// in the order found: none when every one could.
        public let unopenedFolders: [String]
    }

    /// Reads the library at `location`, skipping a folder in it that can't
    /// be opened. Throws when the library's own folder can't be. A library
    /// folder that does not exist yet is empty. A read whose task is
    /// cancelled stops before the next song, throwing `CancellationError`.
    public static func scan(
        in location: LibraryLocation, fileManager: FileManager = .default
    ) throws -> Scan {
        let root = location.folder
        guard fileManager.fileExists(atPath: root.path(percentEncoded: false)) else {
            return Scan(songs: [], unopenedFolders: [])
        }
        var unopened: [URL] = []
        let folders = songFolders(
            in: root, listing: try children(of: root, fileManager: fileManager),
            unopened: &unopened, fileManager: fileManager)
        let songs = try folders.map { folder in
            try Task.checkCancellation()
            return song(at: folder, root: root, fileManager: fileManager)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return Scan(
            songs: songs, unopenedFolders: unopened.map { relativePath(of: $0, under: root) })
    }

    /// Every song in the library, sorted by name, or none: a folder that
    /// can't be opened throws ``LibraryProblems/FoldersNotOpened``, for work
    /// that would go wrong without one of its songs (taking in a reply that
    /// names it). ``scan(in:fileManager:)`` lists the rest.
    public static func songs(
        in location: LibraryLocation, fileManager: FileManager = .default
    ) throws -> [Song] {
        let scan = try scan(in: location, fileManager: fileManager)
        guard scan.unopenedFolders.isEmpty else {
            throw LibraryProblems.FoldersNotOpened(scan.unopenedFolders, in: location.folder)
        }
        return scan.songs
    }

    private static let markers = ["stems", "mixes", "info.json"]

    /// Whether `folder` is a song's own, as the library lists it: it holds
    /// the song's tracks, its mixes or its info. A folder of songs isn't.
    public static func isSong(_ folder: URL, fileManager: FileManager = .default) -> Bool {
        markers.contains {
            fileManager.fileExists(atPath: folder.appending(path: $0).path(percentEncoded: false))
        }
    }

    private static func children(of folder: URL, fileManager: FileManager) throws -> [URL] {
        try fileManager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles])
    }

    /// The song folders at or under `folder`, which holds `children`. A
    /// folder under it that can't be opened goes in `unopened`, and the
    /// rest are still searched.
    private static func songFolders(
        in folder: URL, listing children: [URL], unopened: inout [URL], fileManager: FileManager
    ) -> [URL] {
        let names = Set(children.map(\.lastPathComponent))
        if !names.isDisjoint(with: markers) { return [folder] }
        var found: [URL] = []
        for child in children.filter(isDirectory) {
            let listing: [URL]
            do {
                listing = try Self.children(of: child, fileManager: fileManager)
            } catch {
                unopened.append(child)
                continue
            }
            found += songFolders(
                in: child, listing: listing, unopened: &unopened, fileManager: fileManager)
        }
        return found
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

    /// `folder`'s path under `root`: "sub/19 Warning".
    private static func relativePath(of folder: URL, under root: URL) -> String {
        let rootPath = root.standardizedFileURL.path(percentEncoded: false)
        let path = folder.standardizedFileURL.path(percentEncoded: false)
        return String(path.dropFirst(rootPath.count)).trimmingCharacters(
            in: CharacterSet(charactersIn: "/"))
    }

    private static func song(at folder: URL, root: URL, fileManager: FileManager) -> Song {
        let relative = relativePath(of: folder, under: root)
        return Song(
            name: folder.lastPathComponent,
            relativePath: relative,
            folder: folder,
            stems: StemFiles.find(in: folder.appending(path: "stems"), fileManager: fileManager),
            info: SongInfo.load(from: SongInfo.url(in: folder)),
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
