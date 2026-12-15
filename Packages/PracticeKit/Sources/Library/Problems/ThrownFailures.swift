import Foundation

/// Failures work throws to be said in words of their own, in place of the
/// problem it was attempted as.
extension LibraryProblems {
    /// A failure work throws to be said in words of its own, in place of
    /// the problem the work was attempted as; Try Again redoes the work.
    protocol WordedFailure: Error {
        /// The sentence, for the work attempted as `problem`, beginning
        /// "Still" when it failed `again`.
        func sentence(again: Bool, for problem: Problem) -> String
        /// What to do about it, for the work attempted as `problem`.
        func advice(for problem: Problem) -> String
        /// What to show in Finder: none, to show what the problem names.
        var urls: [URL] { get }
    }

    /// Work that saved one thing but couldn't do what goes with it, nor
    /// undo the first: thrown by the work, it is said in place of the
    /// problem the work was attempted as, and Try Again redoes the work.
    public struct PartlySaved: WordedFailure {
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

        func sentence(again: Bool, for problem: Problem) -> String {
            "Saved \(saved), but \(again ? "still couldn't" : "couldn't") \(notDone)."
        }

        func advice(for problem: Problem) -> String { problem.advice }

        var urls: [URL] { [] }
    }

    /// Folders in the library that couldn't be opened as it was read, so
    /// their songs aren't listed, or in which what was to be deleted
    /// couldn't be: thrown by the work, they are said, shown in Finder,
    /// and Try Again does the work again.
    public struct FoldersNotOpened: WordedFailure {
        /// The folders, relative to the library: "Old/Locked".
        public let folders: [String]
        /// The library's folder.
        public let library: URL

        /// `folders`, relative to `library`, couldn't be opened.
        public init(_ folders: [String], in library: URL) {
            self.folders = folders
            self.library = library
        }

        /// The sentence, for the work attempted as `problem`, beginning
        /// "Still" when it failed `again`.
        func sentence(again: Bool, for problem: Problem) -> String {
            let couldnt = again ? "Still couldn't" : "Couldn't"
            let names = folders.map { "“\($0)”" }
            if problem.kind == .notDeleted {
                let folders =
                    self.folders.count > 1
                    ? "\(self.folders.count) folders in your library, "
                        + names.formatted(.list(type: .and))
                    : "the folder \(names.joined()) in your library"
                return "\(couldnt) delete \(problem.what) in \(folders); the rest are deleted."
            }
            let kept = "They haven't been deleted, and your practice with them is kept."
            guard folders.count > 1 else {
                return "\(couldnt) open the folder \(names.joined()) in your library, so any "
                    + "songs in it aren't listed. \(kept)"
            }
            return "\(couldnt) open \(folders.count) folders in your library, "
                + "\(names.formatted(.list(type: .and))), so any songs in them aren't listed. "
                + kept
        }

        /// What to do about it, for the work attempted as `problem`.
        func advice(for problem: Problem) -> String {
            let them = folders.count > 1 ? "them" : "it"
            let advice =
                "Check that you can open \(them) in Finder. If Finder can't either, select "
                + "\(them), choose File > Get Info and give yourself Read & Write, then click "
                + "Try Again."
            guard problem.kind == .notDeleted else { return advice }
            return "\(advice) \(Problem.triedAsItOpens)"
        }

        /// The folders, to show in Finder.
        var urls: [URL] { folders.map { library.appending(path: $0) } }
    }
}
