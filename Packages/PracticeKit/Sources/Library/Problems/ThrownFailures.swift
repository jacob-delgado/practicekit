import Foundation
import PracticeVocabulary

/// Failures work throws to be said in words of their own, in place of the
/// problem it was attempted as.
extension LibraryProblems {
    /// A failure work throws to be said in words of its own, in place of
    /// the problem the work was attempted as; Try Again redoes the work.
    protocol WordedFailure: Error {
        /// The sentence, beginning "Still" when it failed `again`; nil to
        /// say the problem's own.
        func sentence(again: Bool) -> String?
        /// What to do about it, for the work attempted as `problem`.
        func advice(for problem: Problem) -> String
        /// What to show in Finder: none, to show what the problem names.
        var urls: [URL] { get }
        /// The drive to free space on, as the advice asks; nil when it
        /// doesn't.
        var spaceToFree: LibraryLocation.Disk? { get }
        /// What to do, then Try Again, for the work attempted as
        /// `problem`, as leaving says it.
        func whatToDo(for problem: Problem) -> String
        /// What the work threw that this stands for, when it stands for
        /// one: read for how it failed in the journal.
        var underlyingError: (any Error)? { get }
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

        func sentence(again: Bool) -> String? {
            "Saved \(saved), but \(again ? "still couldn't" : "couldn't") \(notDone)."
        }

        func advice(for problem: Problem) -> String { problem.advice(after: .other) }

        var urls: [URL] { [] }
    }

    /// A change to a person's setup of a song that couldn't be saved, as
    /// what was saved before couldn't be read, and saving would have
    /// erased it: thrown by the save, which reads what was saved first.
    /// Kept for Try Again, which reads it again and saves the change over
    /// it, and asked about by Quit.
    public struct NotReadToChange: WordedFailure {
        /// What was changed: "Harbor Road's speed".
        public let changed: String
        /// What the read threw, which says whether the journal closed.
        public let underlyingError: (any Error)?

        /// A change to `changed` couldn't be saved over what couldn't be
        /// read, as the read threw `readError`.
        public init(changed: String, readError: any Error) {
            self.changed = changed
            self.underlyingError = readError
        }

        func sentence(again: Bool) -> String? {
            "\(again ? "Still couldn't" : "Couldn't") save your change to \(changed): what was "
                + "saved before couldn't be read, and saving would have erased it."
        }

        func advice(for problem: Problem) -> String {
            "\(whatToDo(for: problem)) \(Problem.keptMeanwhile)"
        }

        func whatToDo(for problem: Problem) -> String {
            "Click Try Again to read it again and save your change."
        }

        var urls: [URL] { [] }
    }

    /// Folders in the library that couldn't be opened as it was read, so
    /// their songs aren't listed: thrown by the work that read it, they
    /// are said, shown in Finder, and Try Again reads it again.
    public struct FoldersNotOpened: WordedFailure {
        /// The folders, relative to the library: "Songs/<uuid>".
        public let folders: [String]
        /// The library's folder.
        public let library: URL

        /// `folders`, relative to `library`, couldn't be opened.
        public init(_ folders: [String], in library: URL) {
            self.folders = folders
            self.library = library
        }

        func sentence(again: Bool) -> String? {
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

        func advice(for problem: Problem) -> String {
            let them = folders.count > 1 ? "them" : "it"
            return "Check that you can open \(them) in Finder. If Finder can't either: "
                + "\(LibraryProblems.readAndWriteSteps) Then click Try Again."
        }

        /// The folders, to show in Finder.
        var urls: [URL] { folders.map { library.appending(path: $0) } }
    }

    /// A removed person's recorded takes that couldn't all be deleted:
    /// thrown by the deletion, said beginning with the removal, which
    /// worked, so it never reads as the removal failing. Show in Finder
    /// selects each folder of theirs left, and Try Again deletes again, as
    /// the library's next opening does.
    public struct TakesNotDeleted: WordedFailure, Equatable {
        /// Why their takes weren't all deleted.
        public enum Cause: Equatable, Sendable {
            /// The library couldn't be reached: its folder isn't there, or
            /// couldn't be read. None of their takes was deleted.
            case libraryNotReached
            /// Their takes of these songs couldn't be deleted; every other
            /// song's were.
            case foldersLeft([Left])
        }

        /// The folder of a removed person's takes of a song, which couldn't
        /// be deleted.
        public struct Left: Equatable, Sendable {
            /// The song's title, as the library lists it: "Night Drive".
            public let song: String
            /// Their folder in the song's `takes` folder.
            public let folder: URL

            /// The folder `folder` of a removed person's takes of `song`.
            public init(song: String, folder: URL) {
                self.song = song
                self.folder = folder
            }
        }

        /// The name of the person removed; nil once the journal forgot it.
        public let person: String?
        /// Why their takes weren't all deleted.
        public let cause: Cause

        /// The takes of `person`, removed, weren't all deleted, as `cause`
        /// says.
        public init(of person: String?, _ cause: Cause) {
            self.person = person
            self.cause = cause
        }

        /// Said in two lines at most, as a banner is read at a glance:
        /// what wasn't deleted, and what to do. Every other song's were,
        /// and the library tries again as it next opens, both unsaid.
        func sentence(again: Bool) -> String? {
            let couldnt = again ? "still couldn't" : "couldn't"
            guard let person else { return sentenceOfAPersonRemoved(couldnt: couldnt) }
            switch cause {
            case .libraryNotReached:
                return "\(person) is removed, but PracticeKit \(couldnt) reach your library to "
                    + "delete their recordings."
            case .foldersLeft(let left):
                let named = left.count > 1 ? "\(Self.songs(left))," : Self.songs(left)
                return "\(person) is removed, but their recordings of \(named) \(couldnt) be "
                    + "deleted."
            }
        }

        /// The sentence of a person removed whose name the journal forgot,
        /// once every take of theirs was deleted: one found since, as in a
        /// song put back from the Trash.
        private func sentenceOfAPersonRemoved(couldnt: String) -> String {
            switch cause {
            case .libraryNotReached:
                return "PracticeKit \(couldnt) reach your library to delete a removed person's "
                    + "recordings."
            case .foldersLeft(let left):
                let named = left.count > 1 ? "\(Self.songs(left))," : Self.songs(left)
                return "A removed person's recordings of \(named) \(couldnt) be deleted."
            }
        }

        /// The songs `left`, by title: "“Harbor Road”", or "two songs,
        /// “Harbor Road” and “Night Drive”".
        private static func songs(_ left: [Left]) -> String {
            let titles = left.map { "“\($0.song)”" }
            guard left.count > 1 else { return titles.joined() }
            return "\(left.count.spelledOut) songs, \(titles.formatted(.list(type: .and)))"
        }

        func advice(for problem: Problem) -> String {
            switch cause {
            case .libraryNotReached:
                "Connect its drive, or put its folder back, then click Try Again."
            // Two lines, as the banner is read at a glance: the Get Info
            // steps in brief, Locked and Read & Write, each of which keeps
            // a folder's takes from being deleted.
            case .foldersLeft(let left):
                "Click Show in Finder, then in File › Get Info turn Locked off and give yourself "
                    + "Read & Write on the \(left.count > 1 ? "folders" : "folder"). Then click "
                    + "Try Again."
            }
        }

        /// The folders of theirs left, to show in Finder.
        var urls: [URL] {
            switch cause {
            case .libraryNotReached: []
            case .foldersLeft(let left): left.map(\.folder)
            }
        }
    }
}

extension LibraryProblems.WordedFailure {
    var spaceToFree: LibraryLocation.Disk? { nil }

    var underlyingError: (any Error)? { nil }

    func whatToDo(for problem: LibraryProblems.Problem) -> String {
        LibraryProblems.Problem.whatToDo(after: .other)
    }
}
