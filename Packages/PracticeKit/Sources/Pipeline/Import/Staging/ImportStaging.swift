import Foundation
import Library
import PracticeVocabulary
import Synchronization

/// Where one import assembles its song, or its song's tracks, out of
/// sight, and how they come into the library: a new song's folder is
/// moved in whole; tracks made again are moved in beside the song's own,
/// which play until the journal names the new, and only then are the old
/// deleted. A failure before takes the new back out; a crash before
/// leaves them unseen, as the journal names the old. The song keeps its
/// old tracks or its new, never neither. A new song the journal began
/// whose folder never moved in is forgotten as its working folder is
/// settled. Tracks an earlier build set aside are never deleted: they go
/// to the Trash. A sweep (``ImportSweep``) settles what imports left.
struct ImportStaging {
    /// Moves the file or folder at the first URL to the second. Async,
    /// so a test holds a move partway at an `await`, never blocking a
    /// thread of Swift's pool (`Packages/PracticeKit/CLAUDE.md`, *Tests*).
    typealias Move = @Sendable (URL, URL) async throws -> Void
    /// Moves the file or folder at a URL to the Trash, and returns where
    /// it went.
    typealias Trash = @Sendable (URL) throws -> URL

    /// Tracks made again, moved in beside a song's own: they play once the
    /// journal names them (``keep(_:naming:)``), or go back out of sight
    /// (``undo(_:)``).
    struct Replacement {
        /// The new tracks' folder, in the song.
        let placed: URL
        /// The song's own folders of tracks, which the new replace.
        let old: [URL]
        /// The song's mixes, made from the old tracks.
        let mixes: URL
        /// Where those mixes were put aside; nil when it had none.
        let earlierMixes: URL?
    }

    /// The working folders this run's imports are using, by name: no
    /// sweep touches them.
    private static let inUse = Mutex<Set<String>>([])

    private static var fileManager: FileManager { .default }

    /// The working folder, `.importing/<Mac>/<launch>/<import>`.
    let folder: URL
    private let library: LibraryLocation
    private let songs: any ImportedSongs
    private let move: Move
    private let trash: Trash

    /// A working folder of its own for an import into `library`, which
    /// the journal knows as `songs`, in `launch`, moving with `move`, and
    /// to the Trash with `trash`; in use until it is cleared.
    init(
        in library: LibraryLocation, songs: any ImportedSongs, launch: ImportLaunch,
        move: @escaping Move, trash: @escaping Trash
    ) {
        let name = UUID().uuidString
        let launchFolder = Self.launches(on: launch.mac, in: library).appending(
            path: launch.id.uuidString, directoryHint: .isDirectory)
        launch.holdLock(in: launchFolder)
        folder = launchFolder.appending(path: name, directoryHint: .isDirectory)
        self.library = library
        self.songs = songs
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
    func moveIn(_ song: URL) async throws -> URL {
        let songs = SongFolder.songs(in: library)
        try Self.fileManager.createDirectory(at: songs, withIntermediateDirectories: true)
        let placed = songs.appending(path: song.lastPathComponent, directoryHint: .isDirectory)
        try await move(song, placed)
        return placed
    }

    /// Moves the tracks `newStems` into `song`, beside its own, which play
    /// on. The song's mixes, made from the old tracks, are put aside in
    /// its folder first, so an export never counts them as made, and put
    /// back should the new tracks not move in. The working folder notes
    /// where they went until the replacement ends, for a sweep after a
    /// crash to settle them.
    func moveIn(_ newStems: URL, beside song: URL) async throws -> Replacement {
        let placed = song.appending(path: newStems.lastPathComponent, directoryHint: .isDirectory)
        let old = SongFolder.stemsFolders(in: song)
        let mixes = SongFolder.mixes(in: song)
        let earlierMixes = Self.exists(mixes) ? SongFolder.earlierMixes(in: song) : nil
        if let earlierMixes {
            try MixesAside(in: earlierMixes, notMadeFrom: placed)?.write(in: folder)
            try await move(mixes, earlierMixes)
        }
        do {
            try await move(newStems, placed)
        } catch {
            if let earlierMixes { await putBack(earlierMixes, to: mixes) }
            throw error
        }
        return Replacement(placed: placed, old: old, mixes: mixes, earlierMixes: earlierMixes)
    }

    /// Ends `replacement`, the journal naming its new tracks: the old are
    /// deleted, and the mixes made from them go to the Trash, as
    /// "Earlier mixes of" `title`; a disk without one keeps them aside.
    func keep(_ replacement: Replacement, naming title: String) {
        for old in replacement.old { Self.fileManager.removeWorkingItem(at: old) }
        if let earlierMixes = replacement.earlierMixes {
            // A disk without a Trash keeps them aside: never deleted unasked.
            _ = Self.putInTheTrash(earlierMixes, named: "Earlier mixes of \(title)", trash: trash)
            MixesAside.forget(in: folder)
        }
    }

    /// Undoes `replacement`, the journal still naming the old tracks: the
    /// new go back out of sight, deleted as the import's folder is, and
    /// the mixes come back. New tracks that can't be moved stay, unseen.
    func undo(_ replacement: Replacement) async {
        do {
            try await move(
                replacement.placed, folder.appending(path: replacement.placed.lastPathComponent))
        } catch {
            // Unseen beside the song's own: the journal names the old.
        }
        if let earlierMixes = replacement.earlierMixes {
            await putBack(earlierMixes, to: replacement.mixes)
            MixesAside.forget(in: folder)
        }
    }

    /// Puts the mixes put aside at `earlier` back at `mixes`, as the old
    /// tracks they were made from go back.
    private func putBack(_ earlier: URL, to mixes: URL) async {
        do {
            try await move(earlier, mixes)
        } catch {
            // Aside they stay: Export makes them again, and none is lost.
        }
    }

    /// What `work`, the import, returns, the folder cleared once it ends,
    /// however it ended.
    func cleared<Result>(after work: () async throws -> Result) async throws -> Result {
        do {
            let result = try await work()
            await clear()
            return result
        } catch {
            await clear()
            throw error
        }
    }

    /// Ends the import's use of the folder, however it went: see
    /// ``settle(_:in:trash:abandoning:)``.
    private func clear() async {
        _ = await Self.settle(folder, in: library, trash: trash, abandoning: songs)
        Self.inUse.withLock { _ = $0.remove(folder.lastPathComponent) }
    }

    /// Settles the working folder `folder` of an import into `library` on
    /// this Mac that has ended, or that a crash left: it is deleted, as
    /// what is left in it is done with, new tracks never moved in or never
    /// named by the journal, which importing again makes. A song whose
    /// folder is still in it never moved into the library: `songs` forgets
    /// it first if it was begun, and the folder stays for a later sweep if
    /// it can't. The mixes a replacement put aside go back or on, as the
    /// journal names the tracks they were made from or not
    /// (``settleMixesAside(of:in:trash:songs:)``). Tracks an earlier build
    /// set aside there go to the Trash, never deleted; on a disk without
    /// one, the folder stays for a later sweep. Returns what it did.
    static func settle(
        _ folder: URL, in library: LibraryLocation, trash: Trash,
        abandoning songs: any ImportedSongs
    ) async -> SweptTracks {
        var swept = SweptTracks()
        if let song = songID(in: folder), exists(folder.appending(path: song.folderName)) {
            do {
                try await songs.abandon(song)
            } catch {
                // The journal can't forget it now: the folder, kept, is
                // settled again by a later sweep.
                return swept
            }
        }
        guard await settleMixesAside(of: folder, in: library, trash: trash, songs: songs) else {
            return swept
        }
        let old = oldStems(in: folder)
        if exists(old) {
            let name = await earlierTracksName(in: folder, songs: songs)
            guard let went = putInTheTrash(old, named: name, trash: trash) else { return swept }
            swept.trashed.append(went)
        }
        fileManager.removeWorkingItem(at: folder)
        return swept
    }

    /// Settles the mixes a replacement in the working folder `folder` put
    /// aside in its song's folder, in `library`, and a crash left there
    /// (``MixesAside``): back as the song's while `songs` names the tracks
    /// they were made from, else to the Trash, as ``keep(_:naming:)``
    /// sends them, a disk without one keeping them aside. Returns false,
    /// the folder kept for a later sweep, when the journal can't say which
    /// tracks play.
    private static func settleMixesAside(
        of folder: URL, in library: LibraryLocation, trash: Trash, songs: any ImportedSongs
    ) async -> Bool {
        guard let aside = MixesAside.read(in: folder), let id = songID(in: folder) else {
            return true
        }
        let song = SongFolder.folder(of: id, in: library)
        let earlier = song.appending(path: aside.folder, directoryHint: .isDirectory)
        // Never what the note leads out of the song's folder to.
        guard isFolder(earlier, in: song) else { return true }
        let facts: SongFacts?
        do {
            facts = try await songs.facts(of: [id])[id]
        } catch {
            // Which tracks play is unknown now: a later sweep settles them.
            return false
        }
        let mixes = SongFolder.mixes(in: song)
        if let facts, facts.stemsID != aside.newStemsID {
            guard !exists(mixes) else {
                _ = putInTheTrash(earlier, named: "Earlier mixes of \(facts.title)", trash: trash)
                return true
            }
            do {
                try fileManager.moveItem(at: earlier, to: mixes)
            } catch {
                // Aside they stay: Export makes them again, and none is lost.
            }
            return true
        }
        let title = facts?.title ?? "a song"
        // A disk without a Trash keeps them aside: never deleted unasked.
        _ = putInTheTrash(earlier, named: "Earlier mixes of \(title)", trash: trash)
        return true
    }

    /// Whether `item` is a folder in the folder `parent` itself, not a
    /// link to one elsewhere; not when that can't be read.
    private static func isFolder(_ item: URL, in parent: URL) -> Bool {
        guard
            item.standardizedFileURL.deletingLastPathComponent().pathComponents
                == parent.standardizedFileURL.pathComponents
        else { return false }
        do {
            let values = try item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            return values.isDirectory == true && values.isSymbolicLink != true
        } catch {
            // Gone, or not ours to read: left as it is.
            return false
        }
    }

    /// Puts `item` in the Trash, named `name` there, where the person can
    /// find it, as one item (`ItemName`), whatever title `name` holds, and
    /// numbered beside another of the name ("… 2"), as the Finder numbers
    /// a copy. Returns where it went; nil, kept where it is, on a disk
    /// without a Trash.
    static func putInTheTrash(_ item: URL, named name: String, trash: Trash) -> URL? {
        let trashed: URL
        do {
            trashed = try trash(item)
        } catch {
            // A disk without a Trash: kept where it is.
            return nil
        }
        let there = trashed.deletingLastPathComponent()
        let own = trashed.lastPathComponent
        guard
            let name = ItemName.free(
                name, isTaken: { $0 != own && exists(there.appending(path: $0)) }),
            name != own
        else { return trashed }
        let named = there.appending(path: name, directoryHint: .isDirectory)
        do {
            try fileManager.moveItem(at: trashed, to: named)
            return named
        } catch {
            // In the Trash still, under its own name.
            return trashed
        }
    }

    /// The name in the Trash of the tracks set aside in the working
    /// folder `folder`: "Earlier tracks of Harbor Road", as `songs` titles
    /// the song it names, or "Earlier tracks of a song".
    private static func earlierTracksName(
        in folder: URL, songs: any ImportedSongs
    ) async -> String {
        guard let song = songID(in: folder) else { return "Earlier tracks of a song" }
        do {
            let title = try await songs.facts(of: [song])[song]?.title
            return "Earlier tracks of \(title ?? "a song")"
        } catch {
            // The journal can't title it now: named as a song, the tracks
            // go to the Trash all the same.
            return "Earlier tracks of a song"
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
