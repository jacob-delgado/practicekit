import Foundation
import Observation

/// What couldn't be done in the library folder, its journal or the files
/// beside a song, for the window to say in one sentence with a way to try
/// again. Every screen runs that work through the same one, so a library
/// that can't be written says so once, however many screens tried, and
/// Try Again redoes whatever failed.
@MainActor
@Observable
public final class LibraryProblems {
    /// Something that couldn't be done, named for the person.
    public struct Problem: Hashable {
        fileprivate enum Kind: Hashable {
            case notSaved, notRead, songFileNotRead, notListed, other
        }

        fileprivate let kind: Kind
        fileprivate let what: String
        /// What a save sets, when a later save of it replaces this one.
        fileprivate var subject: AnyHashable?

        /// `what` couldn't be saved: "your goal", "the card's review".
        public static func notSaved(_ what: String) -> Problem {
            Problem(kind: .notSaved, what: what)
        }

        /// `what`, a value of `subject`, couldn't be saved: "the change to
        /// your goal" of that goal. A later save of the same subject
        /// replaces this one, so trying again never undoes a newer change.
        public static func notSaved(_ what: String, of subject: some Hashable) -> Problem {
            Problem(kind: .notSaved, what: what, subject: AnyHashable(subject))
        }

        /// `what` couldn't be read: "today's goals", "this week".
        public static func notRead(_ what: String) -> Problem {
            Problem(kind: .notRead, what: what)
        }

        /// `what`, one of a song's files, couldn't be read: "the song's
        /// sections".
        fileprivate static func songFileNotRead(_ what: String) -> Problem {
            Problem(kind: .songFileNotRead, what: what)
        }

        /// The library's songs couldn't be listed.
        public static var songsNotListed: Problem { Problem(kind: .notListed, what: "your songs") }

        /// `action` couldn't be done: "remove your goal".
        public static func couldNot(_ action: String) -> Problem {
            Problem(kind: .other, what: action)
        }

        /// Whether a later attempt stands in for this one. A read reads
        /// afresh, and a save of a subject sets it anew, so only the latest
        /// counts; any other save carries what was done at its moment (a
        /// rep, an answer), so every one is kept.
        fileprivate var isReplacedByLater: Bool {
            kind == .notRead || kind == .songFileNotRead || kind == .notListed || subject != nil
        }

        /// The file a save writes, when its subject is one.
        fileprivate var savedFile: URL? {
            guard kind == .notSaved else { return nil }
            return subject?.base as? URL
        }

        fileprivate var sentence: String {
            switch kind {
            case .notSaved: "Couldn't save \(what)."
            case .notRead: "Couldn't read \(what) from your journal."
            case .songFileNotRead: "Couldn't read \(what)."
            case .notListed: "Couldn't list \(what)."
            case .other: "Couldn't \(what)."
            }
        }
    }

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

        fileprivate var sentence: String {
            let names = folders.map { "“\($0)”" }
            guard folders.count > 1 else {
                return "Couldn't open the folder \(names.joined()) in your library, so its songs "
                    + "aren't listed."
            }
            return "Couldn't open \(folders.count) folders in your library, "
                + "\(names.formatted(.list(type: .and))), so their songs aren't listed."
        }

        fileprivate var advice: String {
            "Check that you can open \(folders.count > 1 ? "them" : "it") in Finder, then try again."
        }
    }

    private struct Failed {
        let problem: Problem
        let work: @MainActor () throws -> Void
        /// What the work saved before it failed, when it says so.
        var partly: PartlySaved?
        /// The folders a read of the library couldn't open, when it says so.
        var unopened: FoldersNotOpened?
        /// Whether it was a save over a song file that couldn't be read,
        /// refused, so it is never done.
        var isOverUnread = false

        var sentence: String {
            if let unopened { return unopened.sentence }
            if isOverUnread {
                return "Didn't save \(problem.what): its file couldn't be read, and saving now "
                    + "would replace what's in it."
            }
            return partly.map { "Saved \($0.saved), but couldn't \($0.notDone)." }
                ?? problem.sentence
        }

        var advice: String {
            if let unopened { return unopened.advice }
            if isOverUnread { return "Try again to read it, then make your change again." }
            return "Check that your Mac has free space and your library's drive is connected, "
                + "then try again."
        }
    }

    /// Work that failed, oldest first; a read, or a save of a subject, only
    /// once, its latest.
    private var failed: [Failed] = []
    /// Whether the journal didn't open, so nothing is saved at all.
    public private(set) var isNotOpened = false

    /// A song's file set aside as damaged: what it held, and its new name.
    private struct SetAside {
        let what: String
        let name: String
    }

    /// The song files set aside, each said until dismissed.
    private var setAside: [SetAside] = []
    /// A song's files that couldn't be read, not since read: a save over
    /// one would replace what's in it with what the screen shows, all
    /// it has without it. Set as screens are made, so no view watches it.
    @ObservationIgnored private var unreadFiles: Set<URL> = []

    /// Nothing has gone wrong.
    public init() {}

    /// What to tell the person, or nil when all is well: the latest
    /// failure, and what to do about it.
    public var message: String? {
        if isNotOpened {
            return "Your practice journal couldn't be opened, so what you practice isn't being "
                + "saved. Connect the drive your library is on and reopen PracticeKit, or choose "
                + "another library folder."
        }
        guard let latest = failed.last else {
            guard !setAside.isEmpty else { return nil }
            return setAside.map {
                "Couldn't read \($0.what): its file was damaged, so that part starts empty. "
                    + "The damaged file is kept beside the song as \($0.name)."
            }
            .joined(separator: " ")
        }
        return latest.sentence + " " + latest.advice
    }

    /// A folder of the library to show in Finder, as one that couldn't be
    /// opened is what's said; nil otherwise.
    public var folderToShow: URL? {
        guard let unopened = failed.last?.unopened, let first = unopened.folders.first else {
            return nil
        }
        return unopened.library.appending(path: first)
    }

    /// Whether trying again could help: there is failed work to redo.
    public var canTryAgain: Bool { !isNotOpened && !failed.isEmpty }

    /// Runs `work`, unless it saves over a song file that couldn't be read
    /// (``readSongFile(_:file:_:)``), which is refused and said. If it
    /// throws, says `problem` and keeps `work` to try again. A read, or a
    /// save of a subject, replaces an earlier failure of the same problem,
    /// which it fixes if it works; any other failed save is kept until it
    /// is saved.
    /// Returns whether it worked, for a caller that must not keep stale
    /// data.
    @discardableResult
    public func attempt(_ problem: Problem, _ work: @escaping @MainActor () throws -> Void) -> Bool
    {
        // Only a failure to clear changes `failed`: any change redraws every
        // view showing the notice, and work runs as views are made.
        if problem.isReplacedByLater, failed.contains(where: { $0.problem == problem }) {
            failed.removeAll { $0.problem == problem }
        }
        // Refused for good, not kept to try again: once the file is read,
        // what it holds stands, and this change was made without it.
        if let file = problem.savedFile, unreadFiles.contains(file) {
            failed.append(Failed(problem: problem, work: {}, isOverUnread: true))
            return false
        }
        do {
            try work()
            return true
        } catch {
            failed.append(
                Failed(
                    problem: problem, work: work, partly: error as? PartlySaved,
                    unopened: error as? FoldersNotOpened))
            return false
        }
    }

    /// Redoes every failed work, oldest first; what fails again is said again.
    public func tryAgain() {
        let redo = failed
        failed = []
        for item in redo { attempt(item.problem, item.work) }
    }

    /// Whether what is said can be put away: not while the journal isn't
    /// open, since nothing practiced is saved until it is.
    public var canDismiss: Bool { !isNotOpened }

    /// Stops saying what is said: the failures and the work that failed,
    /// or, once none is left, the song files set aside, so a file set aside
    /// behind a failure is still said before it is forgotten. A journal
    /// that didn't open stays said.
    public func dismiss() {
        guard canDismiss else { return }
        guard !failed.isEmpty else {
            setAside = []
            return
        }
        failed = []
    }

    /// Says that reading `what`, one of a song's files, `file`, failed with
    /// `error` as a screen was set up, before it could run the read through
    /// here. Try Again runs `retry`.
    public func songFileFailed(
        _ what: String, file: URL, _ error: any Error,
        retry: @escaping @MainActor () throws -> Void
    ) {
        var failure: (any Error)? = error
        readSongFile(what, file: file) {
            if let first = failure {
                failure = nil
                throw first
            }
            try retry()
        }
    }

    /// Runs `read`, which reads one of a song's files, `file`: `what`
    /// names it, "the song's sections". One that can't be read is said, to
    /// try again, and until it is read no save over it runs: a save made
    /// as ``Problem/notSaved(_:of:)`` of the file is refused and said. One
    /// damaged and set aside (``SongFile/Failure/damaged(setAside:)``) is
    /// said once, and the song goes on as if it had never been saved.
    public func readSongFile(
        _ what: String, file: URL, _ read: @escaping @MainActor () throws -> Void
    ) {
        attempt(.songFileNotRead(what)) { [weak self] in
            // Read, what it sets may be saved, as it is what the file holds.
            self?.unreadFiles.remove(file)
            do {
                try read()
            } catch SongFile.Failure.damaged(let name) {
                self?.noteDamaged(what, keptAs: name)
            } catch {
                self?.unreadFiles.insert(file)
                throw error
            }
        }
    }

    /// Notes that `file`, one of a song's files, was read since it couldn't
    /// be, by a screen made again: a save over it runs again.
    public func noteRead(_ file: URL) {
        unreadFiles.remove(file)
    }

    /// Whether `file`, one of a song's files, couldn't be read and hasn't
    /// been since: a screen saving it on its own must not.
    public func isUnread(_ file: URL) -> Bool {
        unreadFiles.contains(file)
    }

    /// Says that `what`, one of a song's files, was damaged and set aside
    /// beside the song as `name`, found by work that went on without it:
    /// saving a take over a damaged list of takes, say.
    public func noteDamaged(_ what: String, keptAs name: String) {
        setAside.append(SetAside(what: what, name: name))
    }

    /// Notes that the journal couldn't be opened: nothing will be saved
    /// until it is.
    public func noteNotOpened() {
        isNotOpened = true
    }
}
