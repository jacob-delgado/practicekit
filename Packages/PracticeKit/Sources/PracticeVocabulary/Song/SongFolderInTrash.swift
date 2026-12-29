import Foundation

/// A song's folder found in the Trash: where it is, and when it went
/// there, as the disk keeps the date an item was added to its folder;
/// nil on a disk that keeps no such date.
public struct SongFolderInTrash: Equatable, Sendable {
    /// The folder, in the Trash.
    public let folder: URL
    /// When the folder went to the Trash, if the disk says.
    public let movedThereAt: Date?

    /// The song's folder `folder`, moved to the Trash at `movedThereAt`.
    public init(folder: URL, movedThereAt: Date?) {
        self.folder = folder
        self.movedThereAt = movedThereAt
    }
}
