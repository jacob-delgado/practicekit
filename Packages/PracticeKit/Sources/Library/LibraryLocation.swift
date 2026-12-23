import Foundation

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

    /// What to do when the library can't be reached, as when its disk is
    /// disconnected, said wherever that may be why.
    public static let connectTheDrive = "Check that your library's drive is connected"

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
