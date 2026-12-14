import Foundation
import Library

/// One run of the app, on one Mac. Each import assembles its song in a
/// working folder of its run's, under the library's hidden `.importing/`,
/// so a later run can tell what an earlier one left from an import still
/// going, and leave alone what another Mac's runs left: a library synced
/// or shared may be open on two Macs at once.
public struct ImportLaunch: Equatable, Sendable {
    /// The Mac it runs on, or rather the person's account on it.
    public let mac: String
    let id: UUID

    /// A run of its own on `mac`: a test's earlier launch, or another
    /// Mac's.
    public init(on mac: String) {
        self.mac = mac
        id = UUID()
    }

    /// This run of the app.
    public static let current = ImportLaunch(on: thisMac())

    /// Who this Mac and account are to a library's working folders: the
    /// Mac's hardware UUID and the account's user ID. Where the Mac won't
    /// say, a name of this launch's own, which sweeps nothing an earlier
    /// launch left rather than risk another Mac's.
    private static func thisMac() -> String {
        var host = [UInt8](repeating: 0, count: 16)
        var wait = timespec(tv_sec: 1, tv_nsec: 0)
        guard gethostuuid(&host, &wait) == 0 else { return UUID().uuidString }
        return host.map { String(format: "%02X", $0) }.joined() + "-\(getuid())"
    }
}

/// Where one import assembles its song's tracks, out of sight, and how
/// they replace the song's own: the old are moved aside, the new moved in,
/// and only then the old deleted. A failure between puts the old back; a
/// crash between leaves them aside, with the name of their song, for the
/// next launch to put back. The song keeps its old tracks or its new, never
/// neither, and tracks set aside are never deleted unless their song has
/// tracks again: ones whose song can't be found go to the Trash.
struct ImportStaging {
    /// Moves the file or folder at the first URL to the second.
    typealias Move = @Sendable (URL, URL) throws -> Void
    /// Moves the file or folder at a URL to the Trash, and returns where
    /// it went.
    typealias Trash = @Sendable (URL) throws -> URL

    /// Moves as the file system does.
    static let moveItem: Move = { try FileManager.default.moveItem(at: $0, to: $1) }

    private static var fileManager: FileManager { .default }

    /// The working folder, `.importing/<Mac>/<launch>/<import>`.
    let folder: URL
    private let library: LibraryLocation
    private let move: Move
    private let trash: Trash

    /// A working folder of its own for an import into `library` in
    /// `launch`, moving with `move`, and to the Trash with `trash`.
    init(
        in library: LibraryLocation, launch: ImportLaunch, move: @escaping Move,
        trash: @escaping Trash
    ) {
        folder = Self.launches(on: launch.mac, in: library).appending(
            path: "\(launch.id.uuidString)/\(UUID().uuidString)", directoryHint: .isDirectory)
        self.library = library
        self.move = move
        self.trash = trash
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
    /// ``settle(_:in:move:)``.
    func clear() {
        Self.settle(folder, in: library, move: move, trash: trash)
    }

    /// Settles the working folder `folder` of an import into `library`
    /// that has ended, or that an earlier launch left: a song left without
    /// tracks gets its old ones back, and the folder is deleted, unless it
    /// still holds tracks that went nowhere, which a later launch tries
    /// again.
    static func settle(_ folder: URL, in library: LibraryLocation, move: Move, trash: Trash) {
        let old = oldStems(in: folder)
        if fileManager.fileExists(atPath: old.path(percentEncoded: false)) {
            guard putBack(old, from: folder, in: library, move: move, trash: trash) else { return }
        }
        fileManager.removeWorkingItem(at: folder)
    }

    /// Clears away what imports in launches on `launch`'s Mac before it
    /// left in `library`. `launch`'s own imports are left alone, and so are
    /// other Macs': one may be importing into the library now.
    static func sweep(_ library: LibraryLocation, keeping launch: ImportLaunch, trash: Trash) {
        let launches = launches(on: launch.mac, in: library)
        for left in contents(of: launches) where left.lastPathComponent != launch.id.uuidString {
            for folder in contents(of: left) {
                settle(folder, in: library, move: moveItem, trash: trash)
            }
            if contents(of: left).isEmpty { fileManager.removeWorkingItem(at: left) }
        }
    }

    /// Puts the tracks `old` back into their song, unless it has tracks:
    /// the new, moved in. Tracks whose song can't be found, renamed since
    /// or its name lost, go to the Trash, where the person can find them.
    /// Returns whether `old` is dealt with, so the folder can go.
    private static func putBack(
        _ old: URL, from folder: URL, in library: LibraryLocation, move: Move, trash: Trash
    ) -> Bool {
        let name = songName(in: folder)
        let song = name.map { library.folder.appending(path: $0, directoryHint: .isDirectory) }
        guard let song, fileManager.fileExists(atPath: song.path(percentEncoded: false))
        else {
            return putInTheTrash(
                old, named: name.map { "Earlier tracks of \($0)" } ?? "Earlier tracks of a song",
                trash: trash)
        }
        let stems = song.appending(path: "stems", directoryHint: .isDirectory)
        guard !fileManager.fileExists(atPath: stems.path(percentEncoded: false)) else {
            return true
        }
        do {
            try move(old, stems)
            return true
        } catch {
            // The song's only tracks: kept aside for a later launch.
            return false
        }
    }

    /// Puts `item` in the Trash, named `name` there, where the person can
    /// find it. Returns whether it went: a disk without a Trash keeps it.
    private static func putInTheTrash(_ item: URL, named name: String, trash: Trash) -> Bool {
        let trashed: URL
        do {
            trashed = try trash(item)
        } catch {
            // A disk without a Trash: kept where it is.
            return false
        }
        let named = trashed.deletingLastPathComponent().appending(
            path: name, directoryHint: .isDirectory)
        do {
            try fileManager.moveItem(at: trashed, to: named)
        } catch {
            // In the Trash still, under its own name.
        }
        return true
    }

    /// The name of the song whose tracks were moved aside into `folder`;
    /// nil when it can't be read, or isn't a song folder's: lost with the
    /// power, say.
    private static func songName(in folder: URL) -> String? {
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

    /// Where `mac`'s launches import into `library`.
    private static func launches(on mac: String, in library: LibraryLocation) -> URL {
        library.folder.appending(path: ".importing/\(mac)", directoryHint: .isDirectory)
    }

    private static func oldStems(in folder: URL) -> URL {
        folder.appending(path: "replaced", directoryHint: .isDirectory)
    }

    private static func nameFile(in folder: URL) -> URL {
        folder.appending(path: "song")
    }

    private static func exists(_ item: URL) -> Bool {
        fileManager.fileExists(atPath: item.path(percentEncoded: false))
    }

    private static func contents(of folder: URL) -> [URL] {
        do {
            return try fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        } catch {
            // None there, or none that can be listed: nothing to clear.
            return []
        }
    }
}
