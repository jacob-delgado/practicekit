import Foundation
import Library

/// One run of the app. Each import assembles its song in a working folder
/// of its run's, under the library's hidden `.importing/`, so a later run
/// can tell what an earlier one left from an import still going.
public struct ImportLaunch: Equatable, Sendable {
    let id: UUID

    /// A run of its own, as a test's earlier launch.
    public init() {
        id = UUID()
    }

    /// This run of the app.
    public static let current = ImportLaunch()
}

/// Where one import assembles its song's tracks, out of sight, and how
/// they replace the song's own: the old are moved aside, the new moved in,
/// and only then the old deleted. A failure between puts the old back; a
/// crash between leaves them aside, with the name of their song, for the
/// next launch to put back. The song keeps its old tracks or its new, never
/// neither.
struct ImportStaging {
    /// Moves the file or folder at the first URL to the second.
    typealias Move = @Sendable (URL, URL) throws -> Void

    /// Moves as the file system does.
    static let moveItem: Move = { try FileManager.default.moveItem(at: $0, to: $1) }

    private static var fileManager: FileManager { .default }

    /// The working folder, `.importing/<launch>/<import>`.
    let folder: URL
    private let library: LibraryLocation
    private let move: Move

    /// A working folder of its own for an import into `library` in
    /// `launch`, moving with `move`.
    init(in library: LibraryLocation, launch: ImportLaunch, move: @escaping Move) {
        folder = Self.root(of: library).appending(
            path: "\(launch.id.uuidString)/\(UUID().uuidString)", directoryHint: .isDirectory)
        self.library = library
        self.move = move
    }

    /// Where the new tracks are written.
    var newStems: URL { folder.appending(path: "stems", directoryHint: .isDirectory) }

    /// Moves the new tracks into `song`, the song's own moved aside first.
    func moveStems(into song: URL) throws {
        let stems = song.appending(path: "stems", directoryHint: .isDirectory)
        if Self.fileManager.fileExists(atPath: stems.path(percentEncoded: false)) {
            try Data(song.lastPathComponent.utf8).write(to: Self.songName(in: folder))
            try move(stems, Self.oldStems(in: folder))
        }
        try move(newStems, stems)
    }

    /// Ends the import's use of the folder, however it went: see
    /// ``settle(_:in:move:)``.
    func clear() {
        Self.settle(folder, in: library, move: move)
    }

    /// Settles the working folder `folder` of an import into `library`
    /// that has ended, or that an earlier launch left: a song left without
    /// tracks gets its old ones back, and the folder is deleted, unless it
    /// still holds a song's only tracks, which a later launch tries again.
    static func settle(_ folder: URL, in library: LibraryLocation, move: Move) {
        let old = oldStems(in: folder)
        if fileManager.fileExists(atPath: old.path(percentEncoded: false)) {
            guard putBack(old, from: folder, in: library, move: move) else { return }
        }
        fileManager.removeWorkingItem(at: folder)
    }

    /// Clears away what imports in launches before `launch` left in
    /// `library`; `launch`'s own imports are left alone.
    static func sweep(_ library: LibraryLocation, keeping launch: ImportLaunch) {
        for left in contents(of: root(of: library))
        where left.lastPathComponent != launch.id.uuidString {
            for folder in contents(of: left) {
                settle(folder, in: library, move: moveItem)
            }
            if contents(of: left).isEmpty { fileManager.removeWorkingItem(at: left) }
        }
    }

    /// Puts the tracks `old` back into their song, unless it has tracks:
    /// the new, moved in. Returns whether `old` can go: put back, the
    /// song has tracks, or the song is gone.
    private static func putBack(
        _ old: URL, from folder: URL, in library: LibraryLocation, move: Move
    ) -> Bool {
        let name: String
        do {
            name = try String(contentsOf: songName(in: folder), encoding: .utf8)
        } catch {
            // Moved aside only once their song's name was written.
            return true
        }
        let song = library.folder.appending(path: name, directoryHint: .isDirectory)
        let stems = song.appending(path: "stems", directoryHint: .isDirectory)
        guard fileManager.fileExists(atPath: song.path(percentEncoded: false)),
            !fileManager.fileExists(atPath: stems.path(percentEncoded: false))
        else { return true }
        do {
            try move(old, stems)
            return true
        } catch {
            // The song's only tracks: kept aside for a later launch.
            return false
        }
    }

    private static func root(of library: LibraryLocation) -> URL {
        library.folder.appending(path: ".importing", directoryHint: .isDirectory)
    }

    private static func oldStems(in folder: URL) -> URL {
        folder.appending(path: "replaced", directoryHint: .isDirectory)
    }

    private static func songName(in folder: URL) -> URL {
        folder.appending(path: "song")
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
