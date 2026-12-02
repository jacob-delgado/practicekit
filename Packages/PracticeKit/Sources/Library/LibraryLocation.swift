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
}
