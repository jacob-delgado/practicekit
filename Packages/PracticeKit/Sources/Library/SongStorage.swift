import Foundation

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

    /// Moves `song`'s folder in `library`, everything kept beside it, to
    /// the Trash with `trash`, where Finder can put it back. Its practice
    /// is in the journal, which stays, and is its again once the folder
    /// is back. Only ever a song's own folder in `Songs/`, never the
    /// library's. The Trash is asked for, as for
    /// ``trashStems(of:ifStill:trash:)``.
    public static func moveToTrash(
        _ song: Song, in library: LibraryLocation, trash: (URL) throws -> Void
    ) throws {
        try trash(SongFolder.folder(of: song.id, in: library))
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
