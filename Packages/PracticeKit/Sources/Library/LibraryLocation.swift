import Foundation

/// Where the song library lives on disk.
///
/// The library defaults to `~/Music/PracticeKit` so a new user never has to
/// choose a folder before importing their first song.
public struct LibraryLocation: Equatable, Sendable {
    /// The folder that holds one subfolder per song.
    public let folder: URL

    /// A library at an explicit folder, as chosen in Settings.
    public init(folder: URL) {
        self.folder = folder.standardizedFileURL
    }

    /// The default library inside the given user's Music folder.
    public static func standard(musicFolder: URL) -> LibraryLocation {
        LibraryLocation(
            folder: musicFolder.appending(path: "PracticeKit", directoryHint: .isDirectory))
    }

    /// Creates the library folder if it does not exist yet.
    public func prepare(fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// The bytes free for songs on the library's disk, measured at its
    /// folder or, before that is made, the nearest folder above it; nil
    /// when the disk won't say. It reads the disk, so it runs off the
    /// caller's actor.
    @concurrent
    public func freeBytes() async -> Int64? {
        var measured = folder
        while !FileManager.default.fileExists(atPath: measured.path(percentEncoded: false)),
            measured.pathComponents.count > 1
        {
            measured.deleteLastPathComponent()
        }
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
}
