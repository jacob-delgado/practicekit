import Foundation
import Library
import Synchronization

/// Where one import assembles its song's tracks, out of sight, and how
/// they replace the song's own: the old are moved aside, the new moved in,
/// and only then the old deleted. A failure between puts the old back; a
/// crash between leaves them aside, with the name of their song, for a
/// sweep to put back. The song keeps its old tracks or its new, never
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
        case putBack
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

    /// Where the new tracks are written.
    var newStems: URL { folder.appending(path: "stems", directoryHint: .isDirectory) }

    /// Moves the new tracks into `song`, the song's own moved aside first.
    /// The song's mixes, made from the old tracks, are put aside in its
    /// folder before the new tracks come, so an export never counts them
    /// as made, then go to the Trash; a disk without one keeps them aside.
    /// A failure before the new tracks are in puts the mixes back.
    func moveStems(into song: URL) throws {
        let stems = song.appending(path: "stems", directoryHint: .isDirectory)
        guard Self.exists(stems) else {
            try move(newStems, stems)
            return
        }
        try Data(song.lastPathComponent.utf8).write(to: Self.nameFile(in: folder), options: .atomic)
        try move(stems, Self.oldStems(in: folder))
        let mixes = SongFolder.mixes(in: song)
        let earlierMixes = Self.exists(mixes) ? SongFolder.earlierMixes(in: song) : nil
        if let earlierMixes { try move(mixes, earlierMixes) }
        do {
            try move(newStems, stems)
        } catch {
            if let earlierMixes { putBack(earlierMixes, to: mixes) }
            throw error
        }
        if let earlierMixes {
            // A disk without a Trash keeps them aside: never deleted unasked.
            _ = Self.putInTheTrash(
                earlierMixes, named: "Earlier mixes of \(song.lastPathComponent)", trash: trash)
        }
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
        let name = songName(in: folder)
        let old = oldStems(in: folder)
        if exists(old) {
            switch putBack(old, toSongNamed: name, in: library, move: move) {
            case .putBack: swept.putBack.append(name ?? "")
            case .songHasTracks: break
            case .songNotFound:
                let named = name.map { "Earlier tracks of \($0)" } ?? "Earlier tracks of a song"
                guard let went = putInTheTrash(old, named: named, trash: trash) else {
                    return swept
                }
                swept.trashed.append(went)
            case .failed: return swept
            }
        }
        fileManager.removeWorkingItem(at: folder)
        return swept
    }

    /// Puts the tracks `old` back into the song `name`, unless it has
    /// tracks (the new, moved in) or can't be found, renamed since or its
    /// name lost.
    static func putBack(
        _ old: URL, toSongNamed name: String?, in library: LibraryLocation, move: Move
    ) -> PutBack {
        let song = name.map { library.folder.appending(path: $0, directoryHint: .isDirectory) }
        guard let song, exists(song) else { return .songNotFound }
        let stems = song.appending(path: "stems", directoryHint: .isDirectory)
        guard !exists(stems) else { return .songHasTracks }
        do {
            try move(old, stems)
            return .putBack
        } catch {
            // The song's only tracks: kept aside for a later sweep.
            return .failed
        }
    }

    /// Puts `item` in the Trash, named `name` there, where the person can
    /// find it. Returns where it went; nil, kept where it is, on a disk
    /// without a Trash.
    static func putInTheTrash(_ item: URL, named name: String, trash: Trash) -> URL? {
        let trashed: URL
        do {
            trashed = try trash(item)
        } catch {
            // A disk without a Trash: kept where it is.
            return nil
        }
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

    /// The name of the song whose tracks were moved aside into `folder`;
    /// nil when it can't be read, or isn't a song folder's: lost with the
    /// power, say.
    static func songName(in folder: URL) -> String? {
        let name: String
        do {
            name = try String(contentsOf: nameFile(in: folder), encoding: .utf8)
        } catch {
            // Written before the tracks were moved aside: lost since.
            return nil
        }
        guard !name.isEmpty, !name.contains("/"), name != ".", name != ".." else { return nil }
        return name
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
