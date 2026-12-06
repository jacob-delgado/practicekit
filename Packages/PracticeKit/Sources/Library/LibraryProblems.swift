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
            case notSaved, notRead, other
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

        /// `action` couldn't be done: "remove your goal".
        public static func couldNot(_ action: String) -> Problem {
            Problem(kind: .other, what: action)
        }

        /// Whether a later attempt stands in for this one. A read reads
        /// afresh, and a save of a subject sets it anew, so only the latest
        /// counts; any other save carries what was done at its moment (a
        /// rep, an answer), so every one is kept.
        fileprivate var isReplacedByLater: Bool { kind == .notRead || subject != nil }

        fileprivate var sentence: String {
            switch kind {
            case .notSaved: "Couldn't save \(what)."
            case .notRead: "Couldn't read \(what) from your journal."
            case .other: "Couldn't \(what)."
            }
        }
    }

    private struct Failed {
        let problem: Problem
        let work: @MainActor () throws -> Void
    }

    /// Work that failed, oldest first; a read, or a save of a subject, only
    /// once, its latest.
    private var failed: [Failed] = []
    /// Whether the journal didn't open, so nothing is saved at all.
    public private(set) var isNotOpened = false

    /// Nothing has gone wrong.
    public init() {}

    /// What to tell the person, or nil when all is well: the latest
    /// failure, and what to do about it.
    public var message: String? {
        if isNotOpened {
            return "Your practice journal couldn't be opened, so what you practice isn't being "
                + "saved. Connect the drive your library is on and reopen PracticeKit, or choose "
                + "another library folder in Settings."
        }
        guard let latest = failed.last else { return nil }
        return latest.problem.sentence
            + " Check that your Mac has free space and your library's drive is connected, "
            + "then try again."
    }

    /// Whether trying again could help: there is failed work to redo.
    public var canTryAgain: Bool { !isNotOpened && !failed.isEmpty }

    /// Runs `work`. If it throws, says `problem` and keeps `work` to try
    /// again. A read, or a save of a subject, replaces an earlier failure
    /// of the same problem, which it fixes if it works; any other failed
    /// save is kept until it is saved.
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
        do {
            try work()
            return true
        } catch {
            failed.append(Failed(problem: problem, work: work))
            return false
        }
    }

    /// Redoes every failed work, oldest first; what fails again is said again.
    public func tryAgain() {
        let redo = failed
        failed = []
        for item in redo { attempt(item.problem, item.work) }
    }

    /// Stops saying the problem, and forgets the work that failed.
    public func dismiss() {
        failed = []
        isNotOpened = false
    }

    /// Notes that the journal couldn't be opened: nothing will be saved
    /// until it is.
    public func noteNotOpened() {
        isNotOpened = true
    }
}
