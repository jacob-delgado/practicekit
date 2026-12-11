import Foundation

/// The disk space a song's stems and practice mixes take, and deleting
/// either. Deleting stems leaves the song in the library (its `info.json`
/// and mixes stay) but it can no longer play until it is imported again;
/// deleting mixes only removes files Export can make again.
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

    /// Deletes the song's stems. A song without stems is a no-op. The song
    /// keeps an `info.json` (written if it had none), so it stays listed.
    public static func deleteStems(of song: Song, fileManager: FileManager = .default) throws {
        let info = SongInfo.url(in: song.folder)
        if !fileManager.fileExists(atPath: info.path(percentEncoded: false)) {
            try song.info.save(to: info)
        }
        try remove(song.folder.appending(path: "stems"), fileManager: fileManager)
    }

    /// Deletes the song's practice mixes. A song without mixes is a no-op.
    public static func deleteMixes(of song: Song, fileManager: FileManager = .default) throws {
        try remove(song.folder.appending(path: "mixes"), fileManager: fileManager)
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
    public static func moveToTrash(
        _ song: Song, in library: LibraryLocation,
        trash: (URL) throws -> Void = {
            try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
        }
    ) throws {
        let folder = song.folder.standardizedFileURL.path(percentEncoded: false)
        let top = library.folder.standardizedFileURL.path(percentEncoded: false)
        let inside = top.hasSuffix("/") ? top : top + "/"
        guard folder.hasPrefix(inside), folder.count > inside.count else {
            throw RemovalFailure.isTheLibrary
        }
        try trash(song.folder)
    }

    private static func remove(_ folder: URL, fileManager: FileManager) throws {
        guard fileManager.fileExists(atPath: folder.path(percentEncoded: false)) else { return }
        try fileManager.removeItem(at: folder)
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
