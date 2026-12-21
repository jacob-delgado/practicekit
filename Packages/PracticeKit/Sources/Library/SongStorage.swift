import Foundation
import PracticeVocabulary

/// The disk space a song's stems and practice mixes take, and deleting
/// either. Stems go to the Trash, leaving the song in the library (its
/// info and mixes stay), but it can't play until it is imported again
/// from its original file; deleting mixes only removes files Export can
/// make again.
public struct SongStorage: Equatable, Sendable {
    /// Bytes on disk taken by the stems.
    public var stems: Int64
    /// Bytes on disk taken by the practice mixes.
    public var mixes: Int64

    /// The space a song's stems and mixes take, in bytes.
    public init(stems: Int64, mixes: Int64) {
        self.stems = stems
        self.mixes = mixes
    }

    /// The space `song` takes now.
    public static func measure(_ song: Song, fileManager: FileManager = .default) -> SongStorage {
        SongStorage(
            stems: SongFolder.stemsFolders(in: song.folder).reduce(0) {
                $0 + FolderSize.bytes(in: $1, fileManager: fileManager)
            },
            mixes: FolderSize.bytes(in: SongFolder.mixes(in: song.folder), fileManager: fileManager)
        )
    }

    /// Moves the song's stems, every folder of its tracks, to the Trash
    /// with `trash`, where Finder can put them back, if its folder is still
    /// `folder`: one moved or gone since is left alone
    /// (``DeletionFailure/songChanged``). A song without stems is a no-op,
    /// and the song stays listed by its folder. The Trash is asked for,
    /// never a default, so no test's reaches the Mac's.
    public static func trashStems(
        of song: Song, ifStill folder: FolderIdentity, trash: (URL) throws -> Void
    ) throws {
        try check(song, is: folder)
        for stems in SongFolder.stemsFolders(in: song.folder) { try trash(stems) }
    }

    /// Deletes the song's practice mixes, which Export can make again, if
    /// its folder is still `folder` (``DeletionFailure/songChanged``). A
    /// song without mixes is a no-op.
    public static func deleteMixes(of song: Song, ifStill folder: FolderIdentity) throws {
        try check(song, is: folder)
        let mixes = SongFolder.mixes(in: song.folder)
        guard FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false)) else {
            return
        }
        try FileManager.default.removeItem(at: mixes)
    }

    /// Why a song's files weren't deleted.
    public enum DeletionFailure: Error, Equatable {
        /// The song's folder isn't the one the person chose from: moved
        /// or gone since, whose files aren't theirs to delete.
        case songChanged
    }

    /// Throws ``DeletionFailure/songChanged`` unless `song`'s folder is
    /// `folder` still.
    private static func check(_ song: Song, is folder: FolderIdentity) throws {
        let now: FolderIdentity
        do {
            now = try FolderIdentity(of: song.folder)
        } catch {
            throw DeletionFailure.songChanged
        }
        guard now == folder else { throw DeletionFailure.songChanged }
    }

    /// Moves song `id`'s folder in `library`, everything kept beside it,
    /// to the Trash with `trash`, returning where it went there, for Put
    /// Back (``putBack(_:from:in:)``). Its practice is in the journal,
    /// which stays. Only ever a song's own folder in `Songs/`, named by its
    /// ID, never the library's. The Trash is asked for, as for
    /// ``trashStems(of:ifStill:trash:)``.
    public static func moveToTrash(
        _ id: SongID, in library: LibraryLocation, trash: (URL) throws -> URL
    ) throws -> URL {
        try trash(SongFolder.folder(of: id, in: library))
    }
}

/// Why a song's folder couldn't be put back from the Trash.
public enum PutBackFailure: Error, Equatable, Sendable {
    /// The song's folder is back in the library already.
    case inLibraryAlready
    /// The Trash no longer holds the folder: it was emptied.
    case goneFromTrash
    /// The drive whose Trash holds it, named, isn't connected.
    case driveNotConnected(String)
    /// The folder couldn't be moved, as the file system refused.
    case couldNotMove

    /// Whether the library's list is out of date: the folder went from
    /// the Trash, or came back to the library, since the list was read,
    /// so it should be read again.
    public var outdatesTheList: Bool {
        switch self {
        case .goneFromTrash, .inLibraryAlready: true
        case .driveNotConnected, .couldNotMove: false
        }
    }
}

extension SongStorage {
    /// Moves song `id`'s folder from `trashed`, where it went in the
    /// Trash, back to its place in `library`'s Songs folder. Moves
    /// nothing over a folder back already, and says why a folder can't be
    /// reached: its drive gone, or the Trash emptied.
    public static func putBack(
        _ id: SongID, from trashed: URL, in library: LibraryLocation
    ) throws(PutBackFailure) {
        let files = FileManager.default
        let folder = SongFolder.folder(of: id, in: library)
        guard !files.fileExists(atPath: folder.path(percentEncoded: false)) else {
            throw .inLibraryAlready
        }
        guard files.fileExists(atPath: trashed.path(percentEncoded: false)) else {
            if let drive = disconnectedDrive(of: trashed) { throw .driveNotConnected(drive) }
            throw .goneFromTrash
        }
        do {
            try files.createDirectory(
                at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.moveItem(at: trashed, to: folder)
        } catch {
            throw .couldNotMove
        }
    }

    /// The name of the drive under `/Volumes` that `item` is on, when it
    /// isn't connected; nil for the startup disk's, or one connected.
    private static func disconnectedDrive(of item: URL) -> String? {
        let parts = item.pathComponents
        guard parts.count > 2, parts[1] == "Volumes" else { return nil }
        let drive = URL(filePath: "/Volumes/\(parts[2])", directoryHint: .isDirectory)
        return FileManager.default.fileExists(atPath: drive.path(percentEncoded: false))
            ? nil : parts[2]
    }
}

/// The disk space the files in a folder take, counting every file below it.
public enum FolderSize {
    /// The bytes allocated to the files in `folder`; 0 if it does not exist.
    public static func bytes(in folder: URL, fileManager: FileManager = .default) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard let files = fileManager.enumerator(at: folder, includingPropertiesForKeys: keys)
        else {
            return 0
        }
        var total: Int64 = 0
        for case let file as URL in files {
            let values: URLResourceValues
            do {
                values = try file.resourceValues(forKeys: Set(keys))
            } catch {
                continue  // Gone since it was listed, or unmeasurable: it takes no room to count.
            }
            guard values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? 0)
        }
        return total
    }
}
