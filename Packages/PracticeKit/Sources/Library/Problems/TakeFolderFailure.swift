import Foundation

extension LibraryProblems {
    /// Why a take's recording couldn't be saved in its song's folder, or
    /// moved from it: thrown by the take's files in place of what the
    /// file system threw, so what's said names the folder or the drive,
    /// and Show in Finder selects a folder that can't be changed.
    public enum TakeFolderFailure: WordedFailure, Equatable, Sendable {
        /// The song's folder isn't in the library: moved in Finder, or to
        /// the Trash.
        case songFolderGone
        /// The library's folder can't be found: its drive is
        /// disconnected, or the folder was moved.
        case libraryGone
        /// The drive the library is on is full: the Mac's own, or
        /// another, whose space Storage settings can't free.
        case diskFull(LibraryLocation.Disk)
        /// `folder` can't be changed: locked, without permission, or on
        /// a read-only drive. The song's `takes` folder, or the song's
        /// own before it has one.
        case notAllowed(folder: URL)
        /// The drive the library is on has no Trash, as a network drive
        /// may not: a take's recording there can only be deleted for good.
        case noTrash
        /// Anything else.
        case other

        /// What to do for a take of the song `song`, in whole sentences,
        /// the last ending with `next`: "click Try Again".
        public func whatToDo(song: String, then next: String) -> String {
            switch self {
            case .songFolderGone:
                "\(song)'s folder isn't in your library any more: it was moved in Finder or to "
                    + "the Trash. Put it back, then \(next)."
            case .libraryGone:
                "Your library's folder can't be found: its drive is disconnected, or the folder "
                    + "was moved. Connect the drive, or put the folder back, then \(next)."
            case .diskFull(.startup):
                "Your Mac is out of space. Free up some space, then \(next)."
            case .diskFull(.other(let name, _)):
                "“\(name)”, the drive your library is on, is full. Free up some space on it, "
                    + "then \(next)."
            case .notAllowed(let folder):
                "PracticeKit isn't allowed to change \(Self.named(folder, of: song)). "
                    + "\(LibraryProblems.readAndWriteSteps) Then \(next)."
            case .noTrash:
                "The drive your library is on has no Trash, so the take's recording can only be "
                    + "deleted for good. Then \(next)."
            case .other: "\(Problem.freeSpace) Then \(next)."
            }
        }

        /// `folder` as the person knows it: "Harbor Road's takes folder",
        /// or "Harbor Road's folder" before it has one.
        private static func named(_ folder: URL, of song: String) -> String {
            folder.lastPathComponent == "takes" ? "\(song)'s takes folder" : "\(song)'s folder"
        }

        /// Said as the take's save, so takes that failed alike are said
        /// together.
        func sentence(again: Bool) -> String? { nil }

        func advice(for problem: Problem) -> String {
            "\(whatToDo(for: problem)) \(Problem.keptMeanwhile)"
        }

        /// What to do for the take `problem` names, then Try Again.
        func whatToDo(for problem: Problem) -> String {
            whatToDo(song: problem.name ?? "its song", then: "click Try Again")
        }

        /// The folder Show in Finder selects: the one that can't be
        /// changed, for Get Info. None else, as it would only show a
        /// folder that's fine.
        public var folderToShow: URL? {
            if case .notAllowed(let folder) = self { folder } else { nil }
        }

        var urls: [URL] { folderToShow.map { [$0] } ?? [] }

        /// The drive to free space on, when it's full.
        public var spaceToFree: LibraryLocation.Disk? {
            if case .diskFull(let disk) = self { disk } else { nil }
        }
    }

    /// How to let PracticeKit change a folder Show in Finder selects, in
    /// whole sentences, the one recipe every banner and screen gives: a
    /// folder Locked in Finder can't be changed whatever its permissions,
    /// Sharing & Permissions is dimmed until the lock is clicked, and a
    /// folder's own permission doesn't reach what it holds.
    nonisolated public static let readAndWriteSteps =
        "Click Show in Finder, choose File › Get Info and turn Locked off. Then click the lock, "
        + "give yourself Read & Write under Sharing & Permissions, and choose Apply to enclosed "
        + "items from the menu at the bottom."
}
