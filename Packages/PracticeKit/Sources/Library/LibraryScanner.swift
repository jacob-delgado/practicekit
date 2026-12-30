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
    public let coverArt: CoverArtFile?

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
        id: SongID, folder: URL, stems: StemFiles?, facts: SongFacts,
        coverArt: CoverArtFile? = nil
    ) {
        self.id = id
        self.folder = folder
        self.stems = stems
        self.facts = facts
        self.coverArt = coverArt
    }

    /// The song in the folder `found`, as the journal knows it, `facts`:
    /// its tracks are the folder of them its facts name, whole, at the
    /// gain their tags keep.
    public init(_ found: SongFolderFound, facts: SongFacts) {
        self.init(
            id: found.id, folder: found.folder, stems: found.completeStems[facts.stemsID],
            facts: facts, coverArt: found.coverArt)
    }

    /// The song with its `fact` as `value`, as a write to the journal
    /// keeps it: `song.setting(\.tempo, to: corrected)`.
    public func setting<Value>(_ fact: WritableKeyPath<SongFacts, Value>, to value: Value) -> Song {
        var facts = facts
        facts[keyPath: fact] = value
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
    /// The sets of tracks in it holding all four, by the ID each one's
    /// folder is named for, at the gain each set's tags keep: read here,
    /// in the scan, as the songs are joined on the main actor.
    public let completeStems: [UUID: StemFiles]
    /// The sets of `completeStems` whose drums' tags hold a gain that
    /// isn't one, by ID: each plays at none, as a set an earlier
    /// PracticeKit made does, though not for that reason.
    public let unreadableGains: Set<UUID>
    /// The song's artwork, if it has any.
    public let coverArt: CoverArtFile?

    /// A folder as given: nothing is read or checked.
    public init(
        id: SongID, folder: URL, completeStems: [UUID: StemFiles] = [:],
        unreadableGains: Set<UUID> = [], coverArt: CoverArtFile? = nil
    ) {
        self.id = id
        self.folder = folder
        self.completeStems = completeStems
        self.unreadableGains = unreadableGains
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

    /// The song folder of `id` at `folder`; throws when it can't be listed.
    private static func songFolder(
        _ id: SongID, at folder: URL, fileManager: FileManager
    ) throws -> SongFolderFound {
        let inside = try fileManager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        let names = Set(inside.map(\.lastPathComponent))
        let sets = try inside.compactMap { tracks in
            try SongFolder.stemsID(of: tracks).flatMap { stemsID in
                try completeStems(in: tracks, fileManager: fileManager).map { (stemsID, $0) }
            }
        }
        return SongFolderFound(
            id: id, folder: folder,
            completeStems: Dictionary(
                sets.map { ($0, $1.stems) }, uniquingKeysWith: { first, _ in first }),
            unreadableGains: Set(sets.filter(\.1.gainUnreadable).map(\.0)),
            coverArt: CoverArt.names.first(where: names.contains).map {
                CoverArtFile(at: folder.appending(path: $0))
            })
    }

    /// The whole set of tracks in `folder`, at the gain their tags keep,
    /// and whether that gain is one their tags hold but isn't a gain; nil
    /// when one is missing. Throws when the drums can't be read at all,
    /// for the song's folder to be left unopened.
    private static func completeStems(
        in folder: URL, fileManager: FileManager
    ) throws -> (stems: StemFiles, gainUnreadable: Bool)? {
        do {
            return try StemFiles.find(in: folder, fileManager: fileManager).map {
                ($0, gainUnreadable: false)
            }
        } catch is FLACComments.Failure {
            // The drums were read, but not as PracticeKit writes them:
            // damaged, or not its own. Listed whole, keeping no gain,
            // rather than hidden as if deleted: tracks that can't play say
            // so as they open, with what to do, and as Add Again reads
            // them. A read that failed (a drive gone, no permission)
            // throws instead: listed at no gain, the song would play and
            // export quieter, said to be an earlier PracticeKit's.
            return (StemFiles(in: folder, storedGain: nil), gainUnreadable: false)
        } catch is StemFiles.Failure {
            // A gain that isn't one: listed keeping none, as the tracks
            // play, and said to be unreadable rather than an earlier
            // PracticeKit's.
            return (StemFiles(in: folder, storedGain: nil), gainUnreadable: true)
        }
    }
}

/// Where a song's artwork is kept: `cover.jpg` or `cover.png` in its folder.
public enum CoverArt {
    /// The file names artwork is saved under, in the order they are looked for.
    public static let names = ["cover.jpg", "cover.png"]

    /// The artwork in `songFolder`, as it is now: the first of ``names``
    /// there, and when it was written; nil with none.
    public static func file(in songFolder: URL) -> CoverArtFile? {
        names.lazy.map { songFolder.appending(path: $0) }
            .first { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
            .map { CoverArtFile(at: $0) }
    }

    /// The file name for artwork `data`: PNG if it starts with PNG's
    /// signature, JPEG otherwise (the format nearly all embedded art uses).
    public static func fileName(for data: Data) -> String {
        data.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? "cover.png" : "cover.jpg"
    }
}

/// A song's artwork, as a scan found it: its file, and when that was
/// written, which tells a cover saved again over the old from it.
public struct CoverArtFile: Hashable, Sendable {
    /// The artwork's file, `cover.jpg` or `cover.png` in its song's folder.
    public let url: URL
    /// When the file was last written; nil when that can't be read.
    public let written: Date?

    /// The artwork at `url`, as given: nothing is read.
    public init(url: URL, written: Date?) {
        self.url = url
        self.written = written
    }

    /// The artwork at `url`, when it was written read from its disk.
    public init(at url: URL) {
        let written: Date?
        do {
            written = try url.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
        } catch {
            // Shown all the same: only a cover saved over it, unseen until
            // the next launch, is lost.
            written = nil
        }
        self.init(url: url, written: written)
    }
}
