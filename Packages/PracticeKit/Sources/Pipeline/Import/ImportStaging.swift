import Foundation
import Library
import PracticeVocabulary
import Synchronization

/// Where one import assembles its song, or its song's tracks, out of
/// sight, and how they come into the library: a new song's folder is
/// moved in whole; tracks made again replace the song's own as the old
/// are moved aside, the new moved in, and only then the old deleted. A
/// failure between puts the old back; a crash between leaves them aside,
/// with their song's ID, for a sweep to put back. The song keeps its old tracks or its new, never
/// neither, and tracks set aside are never deleted unless their song has
/// tracks again: ones whose song can't be found go to the Trash. A
/// sweep (``ImportSweep``) settles what imports left.
struct ImportStaging {
    /// Moves the file or folder at the first URL to the second.
    typealias Move = @Sendable (URL, URL) throws -> Void
    /// Moves the file or folder at a URL to the Trash, and returns where
    /// it went.
    typealias Trash = @Sendable (URL) throws -> URL

    /// How a song's tracks set aside were put back.
    enum PutBack {
        /// Into the song with the title.
        case putBack(String)
        case songHasTracks
        case songNotFound
        case failed
    }

    /// Moves as the file system does.
    static let moveItem: Move = { try FileManager.default.moveItem(at: $0, to: $1) }

    /// The working folders this run's imports are using, by name: no
    /// sweep touches them.
    private static let inUse = Mutex<Set<String>>([])

    private static var fileManager: FileManager { .default }

    /// The working folder, `.importing/<Mac>/<launch>/<import>`.
    let folder: URL
    private let library: LibraryLocation
    private let move: Move
    private let trash: Trash

    /// A working folder of its own for an import into `library` in
    /// `launch`, moving with `move`, and to the Trash with `trash`; in use
    /// until it is cleared.
    init(
        in library: LibraryLocation, launch: ImportLaunch, move: @escaping Move,
        trash: @escaping Trash
    ) {
        let name = UUID().uuidString
        let launchFolder = Self.launches(on: launch.mac, in: library).appending(
            path: launch.id.uuidString, directoryHint: .isDirectory)
        launch.holdLock(in: launchFolder)
        folder = launchFolder.appending(path: name, directoryHint: .isDirectory)
        self.library = library
        self.move = move
        self.trash = trash
        Self.inUse.withLock { _ = $0.insert(name) }
    }

    /// Where the song `id` is assembled: whole, for a new song, or its
    /// new tracks, for one of the library's. The working folder keeps the
    /// ID, so a sweep after a crash knows the song.
    func song(_ id: SongID) throws -> URL {
        try Self.fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(id.folderName.utf8).write(to: Self.nameFile(in: folder), options: .atomic)
        return folder.appending(path: id.folderName, directoryHint: .isDirectory)
    }

    /// Moves the new song assembled at `song` into the library's songs,
    /// made if need be, and returns where it went.
    func moveIn(_ song: URL) throws -> URL {
        let songs = SongFolder.songs(in: library)
        try Self.fileManager.createDirectory(at: songs, withIntermediateDirectories: true)
        let placed = songs.appending(path: song.lastPathComponent, directoryHint: .isDirectory)
        try move(song, placed)
        return placed
    }

    /// Moves the tracks `newStems` into `song`, the song's own moved aside
    /// first. The song's mixes, made from the old tracks, are put aside in
    /// its folder before the new tracks come, so an export never counts
    /// them as made, then go to the Trash; a disk without one keeps them
    /// aside. A failure before the new tracks are in puts the mixes back.
    func moveStems(_ newStems: URL, into song: URL) throws {
        let placed = song.appending(path: newStems.lastPathComponent, directoryHint: .isDirectory)
        let old = SongFolder.stemsFolders(in: song)
        guard !old.isEmpty else {
            try move(newStems, placed)
            return
        }
        let aside = Self.oldStems(in: folder)
        try Self.fileManager.createDirectory(at: aside, withIntermediateDirectories: true)
        for stems in old { try move(stems, aside.appending(path: stems.lastPathComponent)) }
        let mixes = SongFolder.mixes(in: song)
        let earlierMixes = Self.exists(mixes) ? SongFolder.earlierMixes(in: song) : nil
        if let earlierMixes { try move(mixes, earlierMixes) }
        do {
            try move(newStems, placed)
        } catch {
            if let earlierMixes { putBack(earlierMixes, to: mixes) }
            throw error
        }
        if let earlierMixes {
            // A disk without a Trash keeps them aside: never deleted unasked.
            _ = Self.putInTheTrash(
                earlierMixes, named: "Earlier mixes of \(Self.title(of: song))", trash: trash)
        }
    }

    /// The title of the song in `song`, as its banners and the Trash name
    /// it.
    static func title(of song: URL) -> String {
        SongInfo.load(from: SongInfo.url(in: song)).title ?? Song.untitled
    }

    /// Puts the mixes put aside at `earlier` back at `mixes`, as the old
    /// tracks they were made from go back.
    private func putBack(_ earlier: URL, to mixes: URL) {
        do {
            try move(earlier, mixes)
        } catch {
            // Aside they stay: Export makes them again, and none is lost.
        }
    }

    /// Ends the import's use of the folder, however it went: see
    /// ``settle(_:in:move:trash:)``. Tracks it couldn't put back stay for a
    /// later sweep.
    func clear() {
        _ = Self.settle(folder, in: library, move: move, trash: trash)
        Self.inUse.withLock { _ = $0.remove(folder.lastPathComponent) }
    }

    /// Settles the working folder `folder` of an import on this Mac into
    /// `library` that has ended, or that a crash left: a song left without
    /// tracks gets its old ones back, and the folder is deleted, as what
    /// is left in it is done with: tracks set aside whose song has tracks
    /// again, and new tracks never moved in, which importing again makes.
    /// Tracks that went nowhere stay for a later sweep. Returns what it
    /// did.
    static func settle(
        _ folder: URL, in library: LibraryLocation, move: Move, trash: Trash
    ) -> SweptTracks {
        var swept = SweptTracks()
        let id = songID(in: folder)
        let old = oldStems(in: folder)
        if exists(old) {
            switch putBack(old, toSong: id, in: library, move: move) {
            case .putBack(let title): swept.putBack.append(title)
            case .songHasTracks: break
            case .songNotFound:
                guard
                    let went = putInTheTrash(old, named: "Earlier tracks of a song", trash: trash)
                else {
                    return swept
                }
                swept.trashed.append(went)
            case .failed: return swept
            }
        }
        fileManager.removeWorkingItem(at: folder)
        return swept
    }

    /// Puts the tracks set aside in `old` back into the song `id`, unless
    /// it has tracks (the new, moved in) or can't be found: gone since, or
    /// its ID lost.
    static func putBack(
        _ old: URL, toSong id: SongID?, in library: LibraryLocation, move: Move
    ) -> PutBack {
        let song = id.map { SongFolder.folder(of: $0, in: library) }
        guard let song, exists(song) else { return .songNotFound }
        guard SongFolder.stemsFolders(in: song).isEmpty else { return .songHasTracks }
        do {
            for stems in listing(of: old) ?? [] {
                try move(stems, song.appending(path: stems.lastPathComponent))
            }
            return .putBack(title(of: song))
        } catch {
            // The song's only tracks: kept aside for a later sweep.
            return .failed
        }
    }

    /// Puts `item` in the Trash, named `name` there, where the person can
    /// find it, as one item (`ItemName`), whatever title `name` holds.
    /// Returns where it went; nil, kept where it is, on a disk without a
    /// Trash.
    static func putInTheTrash(_ item: URL, named name: String, trash: Trash) -> URL? {
        let trashed: URL
        do {
            trashed = try trash(item)
        } catch {
            // A disk without a Trash: kept where it is.
            return nil
        }
        guard let name = ItemName.safe(name) else { return trashed }
        let named = trashed.deletingLastPathComponent().appending(
            path: name, directoryHint: .isDirectory)
        do {
            try fileManager.moveItem(at: trashed, to: named)
            return named
        } catch {
            // In the Trash still, under its own name.
            return trashed
        }
    }

    static func isInUse(_ folder: URL) -> Bool {
        inUse.withLock { $0.contains(folder.lastPathComponent) }
    }

    /// The ID of the song whose tracks were moved aside into `folder`;
    /// nil when it can't be read, or isn't a song's: lost with the power,
    /// say.
    static func songID(in folder: URL) -> SongID? {
        do {
            return SongID(folderName: try String(contentsOf: nameFile(in: folder), encoding: .utf8))
        } catch {
            // Written before the tracks were moved aside: lost since.
            return nil
        }
    }

    /// Where imports assemble songs in `library`.
    static func importing(in library: LibraryLocation) -> URL {
        library.folder.appending(path: ".importing", directoryHint: .isDirectory)
    }

    /// Where `mac`'s launches import into `library`.
    private static func launches(on mac: String, in library: LibraryLocation) -> URL {
        importing(in: library).appending(path: mac, directoryHint: .isDirectory)
    }

    static func oldStems(in folder: URL) -> URL {
        folder.appending(path: "replaced", directoryHint: .isDirectory)
    }

    private static func nameFile(in folder: URL) -> URL {
        folder.appending(path: "song")
    }

    static func exists(_ item: URL) -> Bool {
        fileManager.fileExists(atPath: item.path(percentEncoded: false))
    }

    /// What is in `folder`; nil when it isn't a folder, or can't be
    /// listed.
    static func listing(of folder: URL) -> [URL]? {
        do {
            return try fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        } catch {
            // Not a folder, gone, or not ours to list: nothing known in it.
            return nil
        }
    }
}
