import Audio
import Foundation
import PracticeVocabulary

/// One song in the library: a folder named for its ID, holding its
/// tracks and mixes, joined to what the journal knows of it.
public struct Song: Equatable, Sendable, Identifiable {
    /// The song's identity, which names its folder.
    public let id: SongID
    /// The song's folder, `Songs/<id>/` in its library.
    public let folder: URL
    /// The stems, or nil when they were deleted or never finished separating.
    public let stems: StemFiles?
    /// What the journal knows of the song: its title, its tags, its
    /// recording.
    public let facts: SongFacts
    /// The album or song artwork saved beside the song, if it had any.
    public let coverArt: URL?

    /// What a song is called whose title isn't known.
    public static let untitled = "A song without a name"

    /// The song's title, as the library lists it.
    public var name: String { facts.title }

    /// The song's tempo: found, and confirmed.
    public var tempo: SongTempo { facts.tempo }

    /// How far the recording sits from A440; positive is sharp. Nil when
    /// it wasn't measured.
    public var tuningOffset: Semitones? { facts.recordingTuningSemitones.map(Semitones.init) }

    /// Whether the player can open the song: it needs all four stems.
    public var isPlayable: Bool { stems != nil }

    /// The library's folder, which `folder` sits in at `Songs/<id>`.
    public var libraryFolder: URL {
        folder.deletingLastPathComponent().deletingLastPathComponent()
    }

    /// A song made of its parts, taken as given: nothing is read or
    /// checked. The scanner's songs keep their stems in `folder`; these
    /// `stems` may be anywhere, or files that don't exist.
    public init(
        id: SongID, folder: URL, stems: StemFiles?, facts: SongFacts, coverArt: URL? = nil
    ) {
        self.id = id
        self.folder = folder
        self.stems = stems
        self.facts = facts
        self.coverArt = coverArt
    }

    /// The song in the folder `found`, as the journal knows it, `facts`:
    /// its tracks are the folder of them its facts name, whole.
    public init(_ found: SongFolderFound, facts: SongFacts) {
        self.init(
            id: found.id, folder: found.folder,
            stems: found.completeStems[facts.stemsID].flatMap {
                StemFiles.find(in: $0, storedGain: Decibels(facts.stemsGainDB))
            },
            facts: facts, coverArt: found.coverArt)
    }

    /// The song with `tempo` in place of its own, as a correction saves it.
    public func with(_ tempo: SongTempo) -> Song {
        var facts = facts
        facts.tempo = tempo
        return Song(id: id, folder: folder, stems: stems, facts: facts, coverArt: coverArt)
    }

    /// The song with `key` in place of its own, as the key heard saves it.
    public func with(_ key: SongKey) -> Song {
        var facts = facts
        facts.key = key
        return Song(id: id, folder: folder, stems: stems, facts: facts, coverArt: coverArt)
    }
}

/// A song's folder as a scan found it, before it is joined to what the
/// journal knows of the song (``Song/init(_:facts:)``).
public struct SongFolderFound: Equatable, Sendable {
    /// The song the folder is named for.
    public let id: SongID
    /// The folder, `Songs/<id>/`.
    public let folder: URL
    /// The folders of tracks in it holding all four, by the ID each is
    /// named for.
    public let completeStems: [UUID: URL]
    /// The song's artwork, if it has any.
    public let coverArt: URL?

    /// A folder as given: nothing is read or checked.
    public init(id: SongID, folder: URL, completeStems: [UUID: URL] = [:], coverArt: URL? = nil) {
        self.id = id
        self.folder = folder
        self.completeStems = completeStems
        self.coverArt = coverArt
    }
}

/// Finds the songs' folders in a library folder.
///
/// A song is a folder in the library's `Songs/` folder named exactly for
/// its ID (``SongFolder``). Anything else there, or beside it, is left
/// alone and never listed. What a song is called, and which of its
/// folders of tracks plays, is the journal's: the app joins the two.
public enum LibraryScanner {
    /// The song folders of the library, and those in it that couldn't be
    /// opened, whose songs aren't listed.
    public struct Scan: Equatable, Sendable {
        /// Every song folder found, in the order of their names.
        public let folders: [SongFolderFound]
        /// The song folders that couldn't be opened, relative to the
        /// library, in the order found: none when every one could.
        public let unopenedFolders: [String]

        /// The songs of the folders found that `facts` knows, sorted by
        /// name: a folder the journal has nothing of isn't listed.
        public func songs(knowing facts: [SongID: SongFacts]) -> [Song] {
            folders.compactMap { found in facts[found.id].map { Song(found, facts: $0) } }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }

        /// The IDs of the song folders found.
        public var ids: Set<SongID> { Set(folders.map(\.id)) }
    }

    /// Reads the library at `location`, skipping a song folder in it that
    /// can't be opened. Throws when the library's own folders can't be. A
    /// library without songs yet is empty. A read whose task is cancelled
    /// stops before the next song, throwing `CancellationError`.
    public static func scan(
        in location: LibraryLocation, fileManager: FileManager = .default
    ) throws -> Scan {
        var found: [SongFolderFound] = []
        var unopened: [String] = []
        for (id, folder) in try SongFolder.songFolders(in: location, fileManager: fileManager) {
            try Task.checkCancellation()
            do {
                found.append(try songFolder(id, at: folder, fileManager: fileManager))
            } catch {
                unopened.append("\(SongFolder.songsFolderName)/\(id.folderName)")
            }
        }
        return Scan(folders: found, unopenedFolders: unopened)
    }

    /// Every song folder in the library, or none: a folder that can't be
    /// opened throws ``LibraryProblems/FoldersNotOpened``, for work that
    /// would go wrong without one of its songs (taking in a reply that
    /// names it). ``scan(in:fileManager:)`` lists the rest.
    public static func completeScan(
        in location: LibraryLocation, fileManager: FileManager = .default
    ) throws -> Scan {
        let scan = try scan(in: location, fileManager: fileManager)
        guard scan.unopenedFolders.isEmpty else {
            throw LibraryProblems.FoldersNotOpened(scan.unopenedFolders, in: location.folder)
        }
        return scan
    }

    /// The song folder of `id` at `folder`; throws when it can't be listed.
    private static func songFolder(
        _ id: SongID, at folder: URL, fileManager: FileManager
    ) throws -> SongFolderFound {
        let inside = try fileManager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        let names = Set(inside.map(\.lastPathComponent))
        let stems = inside.compactMap { stems in
            SongFolder.stemsID(of: stems).flatMap {
                StemFiles.isComplete(stems, fileManager: fileManager) ? ($0, stems) : nil
            }
        }
        return SongFolderFound(
            id: id, folder: folder,
            completeStems: Dictionary(stems, uniquingKeysWith: { first, _ in first }),
            coverArt: CoverArt.names.first(where: names.contains).map {
                folder.appending(path: $0)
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
