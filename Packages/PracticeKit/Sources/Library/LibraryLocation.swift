import Foundation
import PracticeVocabulary

/// Where the song library lives on disk.
///
/// The library defaults to `~/Music/PracticeKit` so a new user never has to
/// choose a folder before importing their first song.
public struct LibraryLocation: Equatable, Sendable {
    /// The folder that holds the library: its songs in `Songs/`.
    public let folder: URL

    /// A library at an explicit folder, as chosen in Settings.
    public init(folder: URL) {
        self.folder = folder.standardizedFileURL
    }

    /// Which app a library is the default of: the one a person uses, or
    /// a build being worked on, which keeps its songs apart so it never
    /// changes theirs.
    public enum Build: Sendable {
        case release
        case debug

        /// The default library's folder's name.
        var folderName: String {
            switch self {
            case .release: "PracticeKit"
            case .debug: "PracticeKit Debug"
            }
        }
    }

    /// The default library of `build` inside the given user's Music
    /// folder.
    public static func standard(musicFolder: URL, build: Build = .release) -> LibraryLocation {
        LibraryLocation(
            folder: musicFolder.appending(path: build.folderName, directoryHint: .isDirectory))
    }

    /// Creates the library folder if it does not exist yet.
    public func prepare(fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// What to do when the library's folder can't be reached, in whole
    /// sentences, each step its own and saying where to click: it may be
    /// on a drive that isn't connected, or one PracticeKit can't open,
    /// and most libraries are on the Mac itself, so a drive is named only
    /// as an if. A caller adds "Then click Try Again."
    public static let checkTheFolder =
        "Check that your library's folder opens in Finder (Settings › Library › Show in "
        + "Finder). If it's on an external drive, check that the drive is connected."

    /// Whether the library's disk has a Trash: a network or some external
    /// disks have none, so what would go there stays. A disk's Trash is
    /// made on first use, so it is made here if it can be, as putting
    /// something there would. It reads the disk, so it runs off the
    /// caller's actor.
    @concurrent
    public func hasTrash() async -> Bool {
        do {
            _ = try FileManager.default.url(
                for: .trashDirectory, in: .userDomainMask, appropriateFor: nearestFolder(),
                create: true)
            return true
        } catch {
            // None for this disk: what would go to the Trash stays.
            return false
        }
    }

    /// The folders of `songs` the Trash of the library's disk holds, by
    /// song (``SongFolder/folders(of:inTrash:fileManager:)``): none on a
    /// disk with no Trash. It reads the disk, so it runs off the caller's
    /// actor.
    @concurrent
    public func songFoldersInTrash(_ songs: Set<SongID>) async -> [SongID: SongFolderInTrash] {
        let trash: URL
        do {
            trash = try FileManager.default.url(
                for: .trashDirectory, in: .userDomainMask, appropriateFor: nearestFolder(),
                create: false)
        } catch {
            // A disk with no Trash holds no song's folder there.
            return [:]
        }
        return SongFolder.folders(of: songs, inTrash: trash)
    }

    /// Whether `item` is on the library's disk, each judged at its
    /// nearest folder there is: true when either disk won't say, as most
    /// libraries are on the Mac itself, beside everything else. It reads
    /// the disk, so it runs off the caller's actor.
    @concurrent
    public func isOnTheDisk(of item: URL) async -> Bool {
        let disks = [Self.nearestFolder(to: folder), Self.nearestFolder(to: item)].map {
            var nearest = $0
            nearest.removeAllCachedResourceValues()
            do {
                return try nearest.resourceValues(forKeys: [.volumeURLKey]).volume
            } catch {
                // Unknown: taken to be the Mac's own, where most are.
                return nil
            }
        }
        guard let library = disks[0], let other = disks[1] else { return true }
        return library.standardizedFileURL == other.standardizedFileURL
    }

    /// The name of the drive under `/Volumes` the library's folder is on,
    /// read from its path alone; nil for one on the Mac's own disk. Never
    /// asked of the drive, as a drive that won't answer is when it's
    /// needed: a first read that takes long names it.
    public var driveName: String? {
        let parts = folder.pathComponents
        guard parts.count > 2, parts[1] == "Volumes" else { return nil }
        return parts[2]
    }

    /// The disk a library is on, as the Mac frees its space.
    public enum Disk: Equatable, Sendable {
        /// The Mac's startup disk, which Storage settings opens on, and
        /// whose space its recommendations and categories free.
        case startup
        /// Another disk, whose space Storage settings frees none of, and
        /// shows only as a bar under All Volumes…: `name`, as Finder names
        /// it, and its top folder, which Finder opens.
        case other(named: String, at: URL)
    }

    /// The disk the library is on, judged at its folder or, before that
    /// is made, the nearest folder above it; nil when the disk won't say.
    /// It reads the disk, so it runs off the caller's actor.
    @concurrent
    public func disk() async -> Disk? { Self.disk(of: folder) }

    /// The disk `folder` is on, judged at it or, where it isn't there,
    /// the nearest folder above it; nil when the disk won't say. It reads
    /// the disk, so a caller that mustn't wait calls it off its actor.
    public static func disk(of folder: URL) -> Disk? {
        var measured = nearestFolder(to: folder)
        measured.removeAllCachedResourceValues()
        let values: URLResourceValues
        do {
            values = try measured.resourceValues(forKeys: [
                .volumeIsRootFileSystemKey, .volumeLocalizedNameKey, .volumeURLKey,
            ])
        } catch {
            // Unknown: the import screen offers Storage settings, as most
            // libraries are on the Mac itself.
            return nil
        }
        if values.volumeIsRootFileSystem == true { return .startup }
        guard let top = values.volume else { return nil }
        return .other(named: values.volumeLocalizedName ?? top.lastPathComponent, at: top)
    }

    /// The bytes free for songs on the library's disk, measured at its
    /// folder or, before that is made, the nearest folder above it; nil
    /// when the disk won't say. It reads the disk, so it runs off the
    /// caller's actor.
    @concurrent
    public func freeBytes() async -> Int64? {
        var measured = nearestFolder()
        // A URL keeps what it read, and off the main thread nothing
        // clears it: read again, the free space never went down.
        measured.removeAllCachedResourceValues()
        do {
            return try measured.resourceValues(forKeys: [
                .volumeAvailableCapacityForImportantUsageKey
            ]).volumeAvailableCapacityForImportantUsage
        } catch {
            // Unknown: the import screen leaves the free space out, and a
            // disk that fills says so when an import writes
            // (ImportFailure.diskFull).
            return nil
        }
    }

    /// The library's folder or, before that is made, the nearest folder
    /// above it.
    private func nearestFolder() -> URL { Self.nearestFolder(to: folder) }

    /// How Show in Finder shows the library: its folder selected in the
    /// one holding it, or, where it isn't there, as on a drive
    /// disconnected or a folder moved, the nearest folder above it that
    /// is, opened, so what it holds shows, the library missing from it,
    /// never nothing, and never a folder selected in its parent, which
    /// looks as if the library were there.
    public enum InFinder: Equatable, Sendable {
        case select(URL)
        case open(URL)
    }

    /// How Show in Finder shows the library now.
    public var inFinder: InFinder {
        let nearest = nearestFolder()
        return nearest == folder ? .select(folder) : .open(nearest)
    }

    /// Why the library's folder isn't there, in a sentence with what to
    /// do, as far as the Mac can tell: the drive that holds it isn't
    /// connected, or a folder on the way to it is gone from the one that
    /// held it, each named; nil while it's there. It reads the disk, so
    /// it runs off the caller's actor.
    @concurrent
    public func whyNotThere() async -> String? {
        let nearest = nearestFolder()
        guard nearest != folder else { return nil }
        let parts = folder.pathComponents
        if parts.count > 2, parts[1] == "Volumes", nearest.pathComponents.count < 3 {
            return "The drive “\(parts[2])”, which holds your library, isn't connected. Connect "
                + "it, then click Try Again."
        }
        let missing = parts[nearest.pathComponents.count]
        let held = nearest.lastPathComponent
        guard missing == folder.lastPathComponent else {
            return "There's no “\(missing)” folder in “\(held)” any more, which held your "
                + "library. If you moved or renamed it, click Choose… and choose the "
                + "“\(folder.lastPathComponent)” folder inside it."
        }
        return "There's no “\(missing)” folder in “\(held)” any more. If you moved or renamed "
            + "it, click Choose… and choose it where it is now."
    }

    /// `item`, or the nearest folder above it that is there.
    private static func nearestFolder(to item: URL) -> URL {
        var nearest = item
        while !FileManager.default.fileExists(atPath: nearest.path(percentEncoded: false)),
            nearest.pathComponents.count > 1
        {
            nearest.deleteLastPathComponent()
        }
        return nearest
    }
}
