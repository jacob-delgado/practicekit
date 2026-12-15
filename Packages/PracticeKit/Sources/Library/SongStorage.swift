import Foundation

/// The disk space a song's stems and practice mixes take, and deleting
/// either. Stems go to the Trash, leaving the song in the library (its
/// `info.json` and mixes stay), but it can't play until it is imported
/// again from its original file; deleting mixes only removes files
/// Export can make again.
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
            stems: FolderSize.bytes(
                in: song.folder.appending(path: "stems"), fileManager: fileManager),
            mixes: FolderSize.bytes(
                in: song.folder.appending(path: "mixes"), fileManager: fileManager))
    }

    /// Moves the song's stems to the Trash with `trash`, where Finder can
    /// put them back, if its folder is still `folder`: one moved or gone
    /// since, another song perhaps made under its name, is left alone
    /// (``DeletionFailure/songChanged``). A song without stems is a no-op.
    /// The song keeps an `info.json` (written if it had none), so it stays
    /// listed. The Trash is asked for, never a default, so no test's
    /// reaches the Mac's (``macTrash`` in the app).
    public static func trashStems(
        of song: Song, ifStill folder: FolderIdentity, trash: (URL) throws -> Void
    ) throws {
        try check(song, is: folder)
        let info = SongInfo.url(in: song.folder)
        if !FileManager.default.fileExists(atPath: info.path(percentEncoded: false)) {
            try song.info.save(to: info)
        }
        let stems = song.folder.appending(path: "stems")
        guard FileManager.default.fileExists(atPath: stems.path(percentEncoded: false)) else {
            return
        }
        try trash(stems)
    }

    /// Deletes the song's practice mixes, which Export can make again, if
    /// its folder is still `folder` (``DeletionFailure/songChanged``). A
    /// song without mixes is a no-op.
    public static func deleteMixes(of song: Song, ifStill folder: FolderIdentity) throws {
        try check(song, is: folder)
        let mixes = song.folder.appending(path: "mixes")
        guard FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false)) else {
            return
        }
        try FileManager.default.removeItem(at: mixes)
    }

    /// The Mac's Trash, where Finder can put back what is moved there.
    public static let macTrash: @Sendable (URL) throws -> Void = {
        try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
    }

    /// Why a song's files weren't deleted.
    public enum DeletionFailure: Error, Equatable {
        /// The song's folder isn't the one the person chose from: moved
        /// or gone since, another song perhaps made under its name, whose
        /// files aren't theirs to delete.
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

    /// Why a song wasn't moved to the Trash.
    public enum RemovalFailure: Error, Equatable {
        /// The song is the library's own folder, whose tracks sit at its
        /// top: moving it would take every song and the journal with it.
        case isTheLibrary
    }

    /// Moves `song`'s folder, everything kept beside it, to the Trash with
    /// `trash`, where Finder can put it back. Its practice is in the
    /// journal, which stays, and is its again once the folder is back or
    /// the song is imported again. Never the folder of `library` itself.
    /// The Trash is asked for, as for ``trashStems(of:ifStill:trash:)``.
    public static func moveToTrash(
        _ song: Song, in library: LibraryLocation, trash: (URL) throws -> Void
    ) throws {
        let folder = song.folder.standardizedFileURL.path(percentEncoded: false)
        let top = library.folder.standardizedFileURL.path(percentEncoded: false)
        let inside = top.hasSuffix("/") ? top : top + "/"
        guard folder.hasPrefix(inside), folder.count > inside.count else {
            throw RemovalFailure.isTheLibrary
        }
        try trash(song.folder)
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
