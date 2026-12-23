import Foundation
import PracticeVocabulary

/// The disk space a song's stems and practice mixes take, and deleting
/// either. Stems go to the Trash, leaving the song in the library (its
/// info and mixes stay), but it can't play until it is imported again
/// from its original file; deleting mixes removes files Export can make
/// again, and those it can't, made from tracks since made again, go to
/// the Trash where the disk has one.
public struct SongStorage: Equatable, Sendable {
    /// Bytes on disk taken by the stems.
    public var stems: Int64
    /// Bytes on disk taken by the practice mixes, those put aside as
    /// made from tracks since made again too.
    public var mixes: Int64
    /// The mixes put aside, made from tracks since made again, which
    /// Export can't make again: counted in ``mixes`` too.
    public var earlierMixes: EarlierMixes

    /// Mixes put aside, made from tracks since made again: how many, and
    /// the bytes they take.
    public struct EarlierMixes: Equatable, Sendable {
        /// How many mixes: the files put aside, but for Finder's hidden
        /// ones.
        public var files: Int
        /// The bytes on disk they take.
        public var bytes: Int64

        /// `files` mixes taking `bytes`.
        public init(files: Int, bytes: Int64) {
            self.files = files
            self.bytes = bytes
        }

        /// None put aside.
        public static let none = EarlierMixes(files: 0, bytes: 0)
    }

    /// The space a song's stems and mixes take, in bytes, `earlierMixes`
    /// of the mixes put aside.
    public init(stems: Int64, mixes: Int64, earlierMixes: EarlierMixes = .none) {
        self.stems = stems
        self.mixes = mixes
        self.earlierMixes = earlierMixes
    }

    /// The space `song` takes now.
    public static func measure(_ song: Song, fileManager: FileManager = .default) -> SongStorage {
        let aside = earlierMixesFolders(of: song).map {
            FolderSize.files(in: $0, fileManager: fileManager)
        }
        let earlier = EarlierMixes(
            files: aside.reduce(0) { $0 + $1.count }, bytes: aside.reduce(0) { $0 + $1.bytes })
        return SongStorage(
            stems: SongFolder.stemsFolders(in: song.folder).reduce(0) {
                $0 + FolderSize.bytes(in: $1, fileManager: fileManager)
            },
            mixes: FolderSize.bytes(in: SongFolder.mixes(in: song.folder), fileManager: fileManager)
                + earlier.bytes,
            earlierMixes: earlier)
    }

    /// The folders of `song`'s mixes put aside, made from tracks since
    /// made again (``SongFolder/earlierMixes(in:)``).
    private static func earlierMixesFolders(of song: Song) -> [URL] {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: song.folder.path(percentEncoded: false))
        } catch {
            // A folder that can't be listed holds none to find: its mixes
            // folder is measured, or deleted, as it can be.
            return []
        }
        return names.filter(SongFolder.isEarlierMixes).sorted().map {
            song.folder.appending(path: $0, directoryHint: .isDirectory)
        }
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

    /// Where the mixes put aside go as a song's mixes are deleted: Export
    /// can't make them again.
    public enum Disposal {
        /// To the Trash, with the closure, where Finder can put them
        /// back.
        case toTheTrash((URL) throws -> Void)
        /// Deleted for good, on a disk without a Trash, as the person was
        /// told.
        case forGood
    }

    /// Deletes the song's practice mixes, which Export can make again,
    /// once those put aside, made from tracks since made again, go where
    /// `earlierMixes` says, if its folder is still `folder`
    /// (``DeletionFailure/songChanged``). A song without mixes is a
    /// no-op.
    public static func deleteMixes(
        of song: Song, ifStill folder: FolderIdentity, earlierMixes: Disposal
    ) throws {
        try check(song, is: folder)
        for aside in earlierMixesFolders(of: song) {
            switch earlierMixes {
            case .toTheTrash(let trash): try trash(aside)
            case .forGood: try FileManager.default.removeItem(at: aside)
            }
        }
        let mixes = SongFolder.mixes(in: song.folder)
        if FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false)) {
            try FileManager.default.removeItem(at: mixes)
        }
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

extension SongStorage {
    /// What deleting the song's mixes does, for the question asking
    /// first: those Export can make again are deleted, and those made
    /// before the song was separated again, which it can't, go to the
    /// Trash, or for good on a disk without one (`hasTrash`), each said
    /// apart.
    public func deletingMixesSays(hasTrash: Bool) -> String {
        guard earlierMixes.files > 0 else {
            return "This frees \(mixes.formatted(.fileSize)). Export can make them again."
        }
        let one = earlierMixes.files == 1
        let remade = mixes - earlierMixes.bytes
        guard remade > 0 else {
            let freed = mixes.formatted(.fileSize)
            let aside =
                (one ? "The mix" : "The \(earlierMixes.files) mixes")
                + " in “Earlier mixes”, made from the song's tracks before you separated it again,"
            let never = "Export can't make \(one ? "it" : "them") again."
            return hasTrash
                ? "\(aside) \(one ? "goes" : "go") to the Trash in Finder, which frees \(freed) "
                    + "once it's emptied. \(never)"
                : "This frees \(freed). \(aside) \(one ? "is" : "are") deleted for good, as this "
                    + "drive has no Trash. \(never)"
        }
        let freed = (hasTrash ? remade : mixes).formatted(.fileSize)
        let fate =
            hasTrash
            ? "\(one ? "it goes" : "they go") to the Trash in Finder"
            : "\(one ? "it's" : "they're") deleted for good, as this drive has no Trash"
        return "This frees \(freed). Export can make the song's mixes again, but not "
            + "\(one ? "the one" : "the \(earlierMixes.files)") in “Earlier mixes”, made from its "
            + "tracks before you separated it again: \(fate)."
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
        files(in: folder, fileManager: fileManager).bytes
    }

    /// How many files `folder` holds, but for Finder's hidden ones, and
    /// the bytes allocated to them all; none if it does not exist.
    public static func files(
        in folder: URL, fileManager: FileManager = .default
    ) -> (count: Int, bytes: Int64) {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard let files = fileManager.enumerator(at: folder, includingPropertiesForKeys: keys)
        else {
            return (0, 0)
        }
        var count = 0
        var total: Int64 = 0
        for case let file as URL in files {
            let values: URLResourceValues
            do {
                values = try file.resourceValues(forKeys: Set(keys))
            } catch {
                continue  // Gone since it was listed, or unmeasurable: it takes no room to count.
            }
            guard values.isRegularFile == true else { continue }
            if !file.lastPathComponent.hasPrefix(".") { count += 1 }
            total += Int64(values.totalFileAllocatedSize ?? 0)
        }
        return (count, total)
    }
}
