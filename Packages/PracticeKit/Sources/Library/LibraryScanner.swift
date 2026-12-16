import Foundation
import PracticeVocabulary

/// One song in the library: a folder named for its ID, holding its
/// tracks, mixes and info.
public struct Song: Equatable, Sendable, Identifiable {
    /// The song's identity, which names its folder.
    public let id: SongID
    /// The song's folder, `Songs/<id>/` in its library.
    public let folder: URL
    /// The stems, or nil when they were deleted or never finished separating.
    public let stems: StemFiles?
    /// What analysis has learned about the song, and its title.
    public let info: SongInfo
    /// The album or song artwork saved beside the song, if it had any.
    public let coverArt: URL?

    /// What a song is called when its title is lost with its info.
    public static let untitled = "A song without a name"

    /// The song's title, as the library lists it.
    public var name: String { info.title ?? Self.untitled }

    /// The song's folder relative to its library, `Songs/<id>`, which the
    /// journal names it by.
    public var relativePath: String { "\(SongFolder.songsFolderName)/\(id.folderName)" }

    /// Whether the player can open the song: it needs all four stems.
    public var isPlayable: Bool { stems != nil }

    /// The library's folder, which `folder` sits in at `relativePath`.
    public var libraryFolder: URL {
        folder.deletingLastPathComponent().deletingLastPathComponent()
    }

    /// A song made of its parts, taken as given: nothing is read or
    /// checked. The scanner's songs keep their stems in `folder`; these
    /// `stems` may be anywhere, or files that don't exist.
    public init(id: SongID, folder: URL, stems: StemFiles?, info: SongInfo, coverArt: URL?) {
        self.id = id
        self.folder = folder
        self.stems = stems
        self.info = info
        self.coverArt = coverArt
    }

    /// The song with `info` in place of its own, as a save changes it.
    public func with(_ info: SongInfo) -> Song {
        Song(id: id, folder: folder, stems: stems, info: info, coverArt: coverArt)
    }
}

/// Finds the songs in a library folder.
///
/// A song is a folder in the library's `Songs/` folder named exactly for
/// its ID (``SongFolder``). Anything else there, or beside it, is left
/// alone and never listed.
public enum LibraryScanner {
    /// The songs of the library, and the folders in it that couldn't be
    /// opened, whose songs aren't listed.
    public struct Scan: Equatable, Sendable {
        /// Every song found, sorted by name.
        public let songs: [Song]
        /// The song folders that couldn't be opened, relative to the
        /// library, in the order found: none when every one could.
        public let unopenedFolders: [String]
    }

    /// Reads the library at `location`, skipping a song folder in it that
    /// can't be opened. Throws when the library's own folders can't be. A
    /// library without songs yet is empty. A read whose task is cancelled
    /// stops before the next song, throwing `CancellationError`.
    public static func scan(
        in location: LibraryLocation, fileManager: FileManager = .default
    ) throws -> Scan {
        var found: [Song] = []
        var unopened: [String] = []
        for (id, folder) in try SongFolder.songFolders(in: location, fileManager: fileManager) {
            try Task.checkCancellation()
            do {
                found.append(try song(id, at: folder, fileManager: fileManager))
            } catch {
                unopened.append("\(SongFolder.songsFolderName)/\(id.folderName)")
            }
        }
        found.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return Scan(songs: found, unopenedFolders: unopened)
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

    /// The song `id` in `folder`; throws when the folder can't be listed.
    private static func song(
        _ id: SongID, at folder: URL, fileManager: FileManager
    ) throws
        -> Song
    {
        let inside = try fileManager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles])
        let names = Set(inside.map(\.lastPathComponent))
        return Song(
            id: id,
            folder: folder,
            stems: StemFiles.newest(
                among: inside.filter(SongFolder.isStems), fileManager: fileManager),
            info: SongInfo.load(from: SongInfo.url(in: folder)),
            coverArt: CoverArt.names.first(where: names.contains).map { folder.appending(path: $0) }
        )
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
