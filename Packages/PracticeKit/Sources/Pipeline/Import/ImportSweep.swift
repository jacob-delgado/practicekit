import Foundation
import Library

/// What a sweep did with tracks imports left aside, for the person to be
/// told once: put back into their songs, or moved to the Trash.
public struct SweptTracks: Equatable, Sendable {
    /// The songs whose tracks were put back, by title.
    public internal(set) var putBack: [String] = []
    /// Where tracks went in the Trash, each named for its song where that
    /// is known: "Earlier tracks of Harbor Road".
    public internal(set) var trashed: [URL] = []

    /// Nothing done.
    public init() {}

    /// What to tell the person, naming each song and where its tracks
    /// went; nil when nothing was done.
    public var sentence: String? {
        var said: [String] = []
        if putBack.count == 1, let song = putBack.first {
            said.append(
                "An import that was interrupted had set \(song)'s tracks aside; they're back in place."
            )
        } else if !putBack.isEmpty {
            said.append(
                "Imports that were interrupted had set the tracks of "
                    + "\(putBack.formatted(.list(type: .and))) aside; they're back in place.")
        }
        if !trashed.isEmpty {
            let names = trashed.map { "“\($0.lastPathComponent)”" }.formatted(.list(type: .and))
            said.append("Tracks an interrupted import left are in the Trash, as \(names).")
        }
        return said.isEmpty ? nil : said.joined(separator: " ")
    }

    mutating func add(_ other: SweptTracks) {
        putBack += other.putBack
        trashed += other.trashed
    }
}

/// A sweep of what imports left in a library, as a run of the app opens
/// it: this Mac's, but for imports going now, in this run or in another
/// copy of PracticeKit still running (``ImportLaunch``); and, once
/// untouched for a week, another Mac's (or this one's, under the name it
/// had before Migration Assistant) and another build's, which go to the
/// Trash rather than ever be deleted.
struct ImportSweep {
    let library: LibraryLocation
    /// The run sweeping.
    let launch: ImportLaunch
    let trash: ImportStaging.Trash
    let now: Date

    /// How long another Mac's working folder, or another build's, stays
    /// untouched before a sweep takes it as done with. An import
    /// saves in seconds, but a Mac put to sleep as it saves, as a laptop
    /// closed for a week away, finishes as it wakes; past a week, none
    /// is likely still to.
    private static let untouchedFor: TimeInterval = 7 * 24 * 60 * 60

    /// How deep in `.importing` this build keeps working folders:
    /// `<Mac>/<launch>/<import>`.
    private static let workingFolderDepth = 3

    /// What marks an import's working folder, of any build: its song's
    /// ID (or, before, its name), tracks set aside, or an earlier build's
    /// new tracks.
    private static let workingFolderMarks: Set<String> = ["song", "replaced", "stems"]

    /// What an item a sweep comes to is.
    private enum Kind {
        case file
        case folder
        /// It can't be read now.
        case unknown
    }

    /// Sweeps, and returns what it did.
    func run() -> SweptTracks {
        var swept = SweptTracks()
        for left in ImportStaging.listing(of: ImportStaging.importing(in: library)) ?? [] {
            if left.lastPathComponent == launch.mac {
                swept.add(sweep(launches: left))
            } else {
                swept.add(sweepLeftBehind(left, depth: 1))
            }
        }
        return swept
    }

    /// Settles this Mac's working folders in the runs in `launches`: this
    /// run's own that aren't in use; those of runs that have ended, known
    /// by their lock; and, where a run's lock can't be taken or known,
    /// those untouched for a week. Removes the runs then done with.
    private func sweep(launches: URL) -> SweptTracks {
        var swept = SweptTracks()
        for run in ImportStaging.listing(of: launches) ?? [] {
            if run.lastPathComponent == launch.id.uuidString {
                for folder in Self.imports(in: run) where !ImportStaging.isInUse(folder) {
                    swept.add(settle(folder))
                }
                continue
            }
            let lock = LaunchLock.take(in: run)
            defer { lock.release() }
            if case .held = lock { continue }
            for folder in Self.imports(in: run) where lock.isTaken || isUntouched(folder) {
                swept.add(settle(folder))
            }
            removeIfDone(run, lock: lock)
        }
        removeIfDone(launches, lock: .unavailable)
        return swept
    }

    /// Settles this Mac's working folder `folder`
    /// (``ImportStaging/settle(_:in:move:trash:)``).
    private func settle(_ folder: URL) -> SweptTracks {
        ImportStaging.settle(folder, in: library, move: ImportStaging.moveItem, trash: trash)
    }

    /// The working folders in a run's folder `run`: all it holds but its
    /// lock file; none when it can't be listed.
    private static func imports(in run: URL) -> [URL] {
        (ImportStaging.listing(of: run) ?? []).filter {
            $0.lastPathComponent != ImportLaunch.lockFileName
        }
    }

    /// Settles what another Mac, or another build, left at `item`, `depth`
    /// folders into `.importing`, never deleting it, and judging a folder
    /// by one listing: one that can't be listed, even for a moment, is
    /// left alone. A working folder, at whatever depth its build kept it
    /// (``workingFolderMarks``), is settled once untouched for a week
    /// (``settleLeftBehind(_:)``); a folder of them, a Mac's or a run's,
    /// is gone through, unless a run still holds its lock, and removed
    /// once done with (``removeIfDone(_:lock:)``); anything else, once
    /// untouched for a week, goes to the Trash whole. Returns what it did.
    private func sweepLeftBehind(_ item: URL, depth: Int) -> SweptTracks {
        switch Self.kind(of: item) {
        case .unknown:
            return SweptTracks()
        case .file:
            if item.lastPathComponent != ImportLaunch.lockFileName, isUntouched(item) {
                putAside(item)
            }
            return SweptTracks()
        case .folder:
            guard let inside = ImportStaging.listing(of: item) else { return SweptTracks() }
            if !Set(inside.map(\.lastPathComponent)).isDisjoint(with: Self.workingFolderMarks) {
                return isUntouched(item) ? settleLeftBehind(item) : SweptTracks()
            }
            guard depth < Self.workingFolderDepth || inside.isEmpty else {
                if isUntouched(item) { putAside(item) }
                return SweptTracks()
            }
            return sweepLeftBehind(inside, of: item, depth: depth)
        }
    }

    /// Goes through `inside`, what is in the folder `folder` of another
    /// Mac's or build's, `depth` folders into `.importing`, unless a run
    /// still holds the folder's lock, then removes it once done with.
    private func sweepLeftBehind(_ inside: [URL], of folder: URL, depth: Int) -> SweptTracks {
        let lock = LaunchLock.take(in: folder)
        defer { lock.release() }
        if case .held = lock { return SweptTracks() }
        var swept = SweptTracks()
        for child in inside where child.lastPathComponent != ImportLaunch.lockFileName {
            swept.add(sweepLeftBehind(child, depth: depth + 1))
        }
        removeIfDone(folder, lock: lock)
        return swept
    }

    /// Settles the working folder `folder` that another Mac, or another
    /// build, left, never deleting any of it: its song gets the tracks
    /// set aside back if it has none, then the folder goes to the Trash
    /// whole, named for the song. Tracks that couldn't be put back stay
    /// for a later sweep. Returns what it did, the folder said only when
    /// it held tracks.
    private func settleLeftBehind(_ folder: URL) -> SweptTracks {
        var swept = SweptTracks()
        let id = ImportStaging.songID(in: folder)
        let old = ImportStaging.oldStems(in: folder)
        if ImportStaging.exists(old) {
            switch ImportStaging.putBack(
                old, toSong: id, in: library, move: ImportStaging.moveItem)
            {
            case .putBack(let title): swept.putBack.append(title)
            case .songHasTracks, .songNotFound: break
            case .failed: return swept
            }
        }
        let staged = id.map { folder.appending(path: $0.folderName) }
        let holdsTracks =
            ImportStaging.exists(old) || ImportStaging.exists(folder.appending(path: "stems"))
            || staged.map(ImportStaging.exists) == true
        let song = id.map { SongFolder.folder(of: $0, in: library) }.flatMap {
            ImportStaging.exists($0) ? $0 : nil
        }
        let named =
            "Tracks from an interrupted import"
            + (song.map { " of \(ImportStaging.title(of: $0))" } ?? "")
        if let went = ImportStaging.putInTheTrash(folder, named: named, trash: trash), holdsTracks {
            swept.trashed.append(went)
        }
        return swept
    }

    /// Puts `item`, not known to be tracks, in the Trash, unsaid: found
    /// there by its name.
    private func putAside(_ item: URL) {
        _ = ImportStaging.putInTheTrash(item, named: "Left by an interrupted import", trash: trash)
    }

    /// Removes `folder` once nothing is left in it, but for a run's lock
    /// file, empty, which goes first once no run holds it (`lock`): taken
    /// by the sweep, or, where it can't be taken, untouched for a week.
    /// Never removes anything else, nor what comes as it is removed: a
    /// folder that can't be listed counts as full.
    private func removeIfDone(_ folder: URL, lock: LaunchLock) {
        guard let inside = ImportStaging.listing(of: folder) else { return }
        if inside.map(\.lastPathComponent) == [ImportLaunch.lockFileName] {
            let file = folder.appending(path: ImportLaunch.lockFileName)
            guard Self.isEmptyFile(file), lock.isTaken || isUntouched(file),
                unlink(file.path(percentEncoded: false)) == 0
            else { return }
        } else if !inside.isEmpty {
            return
        }
        // Fails, leaving it, if anything came into it since it was listed.
        _ = rmdir(folder.path(percentEncoded: false))
    }

    /// Whether nothing in `item`, a folder or a file, has changed for a
    /// week: no import, on any Mac, is still writing it. A date that
    /// can't be read is taken as recent.
    private func isUntouched(_ item: URL) -> Bool {
        let cutoff = now.addingTimeInterval(-Self.untouchedFor)
        guard case .folder = Self.kind(of: item) else {
            return (Self.modified(item) ?? .distantFuture) < cutoff
        }
        var unreadable = false
        let inside = FileManager.default.enumerator(
            at: item, includingPropertiesForKeys: [.contentModificationDateKey]
        ) { _, _ in
            unreadable = true
            return true
        }
        let items = [item] + (inside?.allObjects.compactMap { $0 as? URL } ?? [])
        return !unreadable && items.allSatisfy { (Self.modified($0) ?? .distantFuture) < cutoff }
    }

    private static func kind(of item: URL) -> Kind {
        do {
            let values = try item.resourceValues(forKeys: [.isDirectoryKey])
            return values.isDirectory == true ? .folder : .file
        } catch {
            // Gone, or not ours to read: left alone.
            return .unknown
        }
    }

    private static func modified(_ item: URL) -> Date? {
        do {
            return try item.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
        } catch {
            // Unknown: taken as recent, so nothing is swept on a guess.
            return nil
        }
    }

    private static func isEmptyFile(_ file: URL) -> Bool {
        do {
            return try file.resourceValues(forKeys: [.fileSizeKey]).fileSize == 0
        } catch {
            // Unknown: kept.
            return false
        }
    }
}
