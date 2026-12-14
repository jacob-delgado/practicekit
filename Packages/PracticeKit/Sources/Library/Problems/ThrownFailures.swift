import Foundation

/// Failures work throws to be said in words of their own, in place of the
/// problem it was attempted as.
extension LibraryProblems {
    /// Work that saved one thing but couldn't do what goes with it, nor
    /// undo the first: thrown by the work, it is said in place of the
    /// problem the work was attempted as, and Try Again redoes the work.
    public struct PartlySaved: Error {
        /// What was saved: "Harbor Road's new tempo".
        public let saved: String
        /// What couldn't be done with it: "move the runs played at its old
        /// tempo to match".
        public let notDone: String

        /// `saved` was saved, but `notDone` couldn't be done.
        public init(saved: String, notDone: String) {
            self.saved = saved
            self.notDone = notDone
        }
    }

    /// Folders in the library that couldn't be opened as it was read, so
    /// their songs aren't listed: thrown by the work that read it, they
    /// are said, the first shown in Finder, and Try Again reads it again.
    public struct FoldersNotOpened: Error {
        /// The folders, relative to the library: "Old/Locked".
        public let folders: [String]
        /// The library's folder.
        public let library: URL

        /// `folders`, relative to `library`, couldn't be opened.
        public init(_ folders: [String], in library: URL) {
            self.folders = folders
            self.library = library
        }

        func sentence(again: Bool) -> String {
            let couldnt = again ? "Still couldn't" : "Couldn't"
            let names = folders.map { "“\($0)”" }
            let kept = "They haven't been deleted, and your practice with them is kept."
            guard folders.count > 1 else {
                return "\(couldnt) open the folder \(names.joined()) in your library, so any "
                    + "songs in it aren't listed. \(kept)"
            }
            return "\(couldnt) open \(folders.count) folders in your library, "
                + "\(names.formatted(.list(type: .and))), so any songs in them aren't listed. "
                + kept
        }

        var advice: String {
            let them = folders.count > 1 ? "them" : "it"
            return "Check that you can open \(them) in Finder. If Finder can't either, select "
                + "\(them), choose File > Get Info and give yourself Read & Write, then click "
                + "Try Again."
        }

        /// The folders, to show in Finder.
        var urls: [URL] { folders.map { library.appending(path: $0) } }
    }
}
