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
            /// A change to a song file that couldn't be read first.
            case songFileNotReadToChange
            /// A change refused over a song file that couldn't be read.
            case refused(SongFileReads.RefusedChange)
        }

        fileprivate let kind: Kind
        fileprivate let what: String
        /// What a save sets, when a later save of it replaces this one.
        fileprivate var subject: AnyHashable?
        /// Whose work it was, nil for the library's, which is everyone's:
        /// another person's work of the same never replaces it.
        fileprivate var owner: Owner?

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

        /// `what`, one of a song's files, `file`, couldn't be read:
        /// "Harbor Road's sections".
        static func songFileNotRead(_ what: String, file: URL) -> Problem {
            Problem(kind: .songFileNotRead, what: what, subject: AnyHashable(file))
        }

        /// `what`, one of a song's files, `file`, couldn't be read to change
        /// it: "Harbor Road's key". Another screen's read of the file
        /// doesn't stand in for it, as Try Again also makes the change.
        static func songFileNotReadToChange(_ what: String, file: URL) -> Problem {
            Problem(kind: .songFileNotReadToChange, what: what, subject: AnyHashable(file))
        }

        /// The library's songs couldn't be listed by `reader`, a window's
        /// list: each window's is tried again.
        public static func songsNotListed(by reader: some Hashable) -> Problem {
            Problem(kind: .notListed, what: "your songs", subject: AnyHashable(reader))
        }

        /// `action` couldn't be done: "remove your goal".
        public static func couldNot(_ action: String) -> Problem {
            Problem(kind: .other, what: action)
        }

        /// `action`, done with `subject`, couldn't be done: "set Harbor
        /// Road's tuning" from transpose.txt. A later attempt of the same
        /// replaces this one, so work done each time a song opens is said
        /// once, and no more once it works.
        public static func couldNot(_ action: String, of subject: some Hashable) -> Problem {
            Problem(kind: .other, what: action, subject: AnyHashable(subject))
        }

        /// Whether a later attempt stands in for this one. A read reads
        /// afresh, and a save of a subject sets it anew, so only the latest
        /// counts; any other save carries what was done at its moment (a
        /// rep, an answer), so every one is kept.
        fileprivate var isReplacedByLater: Bool {
            kind == .notRead || kind == .notListed || subject != nil
        }

        /// The song file it couldn't read, or wouldn't save over.
        fileprivate var songFile: URL? {
            switch kind {
            case .songFileNotRead, .songFileNotReadToChange, .refused: subject?.base as? URL
            case .notSaved, .notRead, .notListed, .other: nil
            }
        }

        /// What trying it again does: a refused change reads its file
        /// again, as nothing can be saved over it until it is read.
        fileprivate var retried: Problem {
            guard case .refused = kind, let songFile else { return self }
            return .songFileNotRead(what, file: songFile)
        }

        /// The sentence, beginning "Still" when it failed `again`, said as
        /// its owner's when someone else is `practicing`.
        fileprivate func sentence(again: Bool, practicing: Owner?) -> String {
            let couldnt = again ? "Still couldn't" : "Couldn't"
            let what = owner == practicing ? what : whose
            return switch kind {
            case .notSaved: "\(couldnt) save \(what)."
            case .notRead: "\(couldnt) read \(what) from your journal."
            case .songFileNotRead:
                "\(couldnt) read \(what), so what was saved isn't shown; it's still in the "
                    + "song's folder."
            case .songFileNotReadToChange:
                "\(couldnt) read \(what) to save a change to it; what was saved is still in "
                    + "the song's folder."
            case .refused(.isNotMade):
                "Your change to \(what) wasn't saved: what was saved before couldn't be read, "
                    + "and saving would have erased it."
            case .refused(.lastsUntilLeft):
                "Your change to \(what) lasts only until you leave the song: what was saved "
                    + "before couldn't be read, and saving would have erased it."
            case .notListed: "\(couldnt) list \(what)."
            case .other: "\(couldnt) \(what)."
            }
        }

        /// What to do about it.
        fileprivate var advice: String {
            let canOpen =
                "\(LibraryLocation.connectTheDrive) and that you can open the file in Finder"
            return switch kind {
            case .songFileNotRead, .songFileNotReadToChange: "\(canOpen), then click Try Again."
            case .refused(.isNotMade): "\(canOpen), click Try Again, then make your change again."
            case .refused(.lastsUntilLeft):
                "\(canOpen), then click Try Again to put back what was saved."
            case .notRead, .notListed:
                "\(LibraryLocation.connectTheDrive), then try again."
            case .notSaved:
                "\(Self.freeSpace), then click Try Again. Until then, PracticeKit keeps what "
                    + "wasn't saved."
            case .other: "\(Self.freeSpace), then try again."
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

        fileprivate func sentence(again: Bool) -> String {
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

        fileprivate var advice: String {
            let them = folders.count > 1 ? "them" : "it"
            return "Check that you can open \(them) in Finder. If Finder can't either, select "
                + "\(them), choose File > Get Info and give yourself Read & Write, then click "
                + "Try Again."
        }

        /// The folders, to show in Finder.
        fileprivate var urls: [URL] { folders.map { library.appending(path: $0) } }
    }

    /// Work to redo: done at once, or begun anew by its caller, as work
    /// that waits on work away from the main actor (a window's list of
    /// songs) is, so a newer attempt the caller begins gives it up.
    private enum Work {
        case atOnce(@MainActor () throws -> Void)
        case begunAgain(@MainActor () -> Void)
    }

    private struct Failed {
        var problem: Problem
        let work: Work
        /// What the work saved before it failed, when it says so.
        var partly: PartlySaved?
        /// The folders a read of the library couldn't open, when it says so.
        var unopened: FoldersNotOpened?
        /// Whether it failed when tried again.
        var isAgain = false
        /// Whether it waits, unsaid, for its owner to practice: dismissed
        /// while someone else did.
        var waits = false

        func sentence(practicing: Owner?) -> String {
            if let unopened { return unopened.sentence(again: isAgain) }
            return partly.map {
                "Saved \($0.saved), but \(isAgain ? "still couldn't" : "couldn't") \($0.notDone)."
            } ?? problem.sentence(again: isAgain, practicing: practicing)
        }

        var advice: String { unopened?.advice ?? problem.advice }

        /// Whether quitting loses it: a save that failed.
        var isLostAtQuit: Bool { problem.kind == .notSaved }
    }

    /// Work that failed, oldest first; a read, or a save of a subject, only
    /// once, its latest.
    private var failed: [Failed] = []
    /// What failed and is said, oldest first: all but what waits for its
    /// owner.
    private var said: [Failed] { failed.filter { !$0.waits } }
    /// Whether the journal didn't open, so nothing is saved at all.
    public private(set) var isNotOpened = false
    /// Who practices, nil while nobody does: what failed for someone else
    /// is said with their name.
    private var practicing: Owner?
    /// How many times Try Again got work done, counted: what it saved may
    /// be for screens made before, so a window reads its own again on each.
    public private(set) var retriesThatWorked = 0
    /// Work Try Again began anew through its caller and not yet attempted:
    /// if it fails, it is said beginning "Still".
    private var begunAgain: Set<Problem> = []

    /// The song files set aside, each said until dismissed.
    private var damaged = DamagedSongFiles()

    /// What was done, each said until dismissed, after the files set aside.
    private var told: [Told] = []

    /// Nothing has gone wrong.
    public init() {}

    /// What to tell the person, or nil when all is well: the latest
    /// failure, and what to do about it; with none, the files set aside
    /// and what was done.
    public var message: String? {
        if isNotOpened {
            return "Your practice journal couldn't be opened, so what you practice isn't being "
                + "saved. Connect the drive your library is on and reopen PracticeKit, or choose "
                + "another library folder."
        }
        guard let latest = said.last else { return notes }
        return latest.sentence(practicing: practicing) + " " + latest.advice
    }

    /// More on what's said, for its help: the names damaged files set
    /// aside were kept under, while they are said; nil otherwise.
    public var help: String? {
        isNotOpened || !said.isEmpty ? nil : damaged.help
    }

    /// What to show in Finder, as what's said is there: the folders of the
    /// library that couldn't be opened, the song file that couldn't be
    /// read, or the damaged files set aside and what was told of; none
    /// otherwise.
    public var toShowInFinder: [URL] {
        guard !isNotOpened else { return [] }
        guard let latest = said.last else { return damaged.urls + told.flatMap(\.urls) }
        if let unopened = latest.unopened { return unopened.urls }
        return latest.problem.songFile.map { [$0] } ?? []
    }

    /// Whether trying again could help: there is failed work to redo.
    public var canTryAgain: Bool { !isNotOpened && !said.isEmpty }

    /// Runs `work`. If it throws, says `problem` and keeps `work` to try
    /// again. A read, or a save of a subject, replaces an earlier failure
    /// of the same problem, which it fixes if it works; any other failed
    /// save is kept until it is saved.
    /// Returns whether it worked, for a caller that must not keep stale
    /// data.
    @discardableResult
    public func attempt(_ problem: Problem, _ work: @escaping @MainActor () throws -> Void) -> Bool
    {
        attempt(problem, work, isAgain: false)
    }

    @discardableResult
    private func attempt(
        _ problem: Problem, _ work: @escaping @MainActor () throws -> Void, isAgain: Bool
    ) -> Bool {
        clear(problem)
        do {
            try work()
            return true
        } catch {
            say(problem, failedWith: error, retry: work, isAgain: isAgain)
            return false
        }
    }

    /// Says no more that `file`, a song's file, couldn't be read: a screen
    /// has read it since. A change another screen refused over it stays
    /// said, as that screen still holds what it couldn't read, and so does
    /// a change that couldn't read it first, which Try Again makes.
    func noteRead(_ file: URL) {
        let isSaid = { (failed: Failed) in
            failed.problem.kind == .songFileNotRead && failed.problem.songFile == file
        }
        // Nothing is written when nothing is said, as a write draws every
        // notice again.
        if failed.contains(where: isSaid) { failed.removeAll(where: isSaid) }
    }

    /// Stops saying an earlier failure `problem` replaces. Only a failure
    /// to clear changes `failed`: any change redraws every view showing
    /// the notice, and work runs as views are made.
    private func clear(_ problem: Problem) {
        if problem.isReplacedByLater, failed.contains(where: { $0.problem == problem }) {
            failed.removeAll { $0.problem == problem }
        }
    }

    /// Says `problem`, whose work failed with `error`; Try Again runs
    /// `retry`.
    func say(
        _ problem: Problem, failedWith error: any Error,
        retry: @escaping @MainActor () throws -> Void, isAgain: Bool = false
    ) {
        clear(problem)
        // A read for someone not practicing read into screens nobody sees.
        if problem.kind == .notRead, let owner = problem.owner, owner != practicing { return }
        failed.append(
            Failed(
                problem: problem, work: .atOnce(retry), partly: error as? PartlySaved,
                unopened: error as? FoldersNotOpened, isAgain: isAgain))
    }

    /// Says that a change to `what`, kept in `file`, was refused, as
    /// `refused` says, because the file couldn't be read; Try Again runs
    /// `readAgain`, said as the read if it fails.
    func refuse(
        _ what: String, over file: URL, _ refused: SongFileReads.RefusedChange,
        readAgain: @escaping @MainActor () throws -> Void
    ) {
        let problem = Problem(kind: .refused(refused), what: what, subject: AnyHashable(file))
        clear(problem)
        failed.append(Failed(problem: problem, work: .atOnce(readAgain)))
    }

    /// Redoes every failed work said, oldest first; what fails again is
    /// said again, beginning "Still". Work that waits on other work is
    /// begun anew by its caller, and said when it ends; what waits for its
    /// owner to practice waits on.
    public func tryAgain() {
        let redo = said
        failed.removeAll { !$0.waits }
        var worked = false
        defer { if worked { retriesThatWorked += 1 } }
        for item in redo {
            switch item.work {
            case .atOnce(let work):
                if attempt(item.problem.retried, work, isAgain: true) { worked = true }
            case .begunAgain(let begin):
                begunAgain.insert(item.problem)
                begin()
            }
        }
    }

    /// Whether what is said can be put away: not while the journal isn't
    /// open, since nothing practiced is saved until it is.
    public var canDismiss: Bool { !isNotOpened }

    /// Stops saying what is said: the failures and the work that failed,
    /// or, once none is left, the song files set aside and what was told,
    /// so either, behind a failure, is still said before it is forgotten. What failed
    /// for someone not practicing isn't the one practicing's to put away:
    /// it waits, unsaid, until they practice. A journal that didn't open
    /// stays said.
    public func dismiss() {
        guard canDismiss else { return }
        guard !said.isEmpty else {
            damaged = DamagedSongFiles()
            told = []
            return
        }
        failed = failed.compactMap { failed in
            guard let owner = failed.problem.owner, owner != practicing else { return nil }
            var waiting = failed
            waiting.waits = true
            return waiting
        }
    }

    /// Notes that the journal couldn't be opened: nothing will be saved
    /// until it is.
    public func noteNotOpened() {
        isNotOpened = true
    }
}

/// Work that waits on work away from the main actor.
extension LibraryProblems {
    /// Runs `work`, which waits on work away from the main actor (reading
    /// the library's songs), as ``attempt(_:_:)`` runs work done at once:
    /// if it throws, says `problem`. Try Again calls `beginAgain`, which
    /// begins the work anew as its caller would, never `work` itself: a
    /// caller that gives up an older attempt for a newer one (a window's
    /// list read again) gives up the retry alike, so a newer read always
    /// wins. Returns whether it worked.
    @discardableResult
    public func attempt(
        _ problem: Problem, beginAgain: @escaping @MainActor () -> Void,
        _ work: @MainActor () async throws -> Void
    ) async -> Bool {
        let isAgain = begunAgain.remove(problem) != nil
        clear(problem)
        do {
            try await work()
            return true
        } catch {
            clear(problem)
            failed.append(
                Failed(
                    problem: problem, work: .begunAgain(beginAgain), partly: error as? PartlySaved,
                    unopened: error as? FoldersNotOpened, isAgain: isAgain))
            return false
        }
    }
}

/// A song's own files.
extension LibraryProblems {
    /// Says that reading `what`, one of a song's files, `file`, failed with
    /// `error`, read where its failure couldn't be said at once: off the
    /// main actor. Try Again runs `retry`. One damaged and set aside
    /// (``SongFile/Failure/damaged(setAside:)``) is said once.
    public func songFileFailed(
        _ what: String, file: URL, _ error: any Error,
        retry: @escaping @MainActor () throws -> Void
    ) {
        if case SongFile.Failure.damaged(let name) = error {
            return noteDamaged(what, keptAs: name, in: file.deletingLastPathComponent())
        }
        say(.songFileNotRead(what, file: file), failedWith: error, retry: retry)
    }

    /// Runs `read`, which reads one of a song's files, `file`, to change it
    /// and save it back at once: `what` names it, "the song's key". One that
    /// can't be read is said, to try again. One damaged and set aside is
    /// said once, and the work goes on as if it had never been saved. A
    /// screen that keeps what it read uses ``SongFileReads``.
    public func readSongFile(
        _ what: String, file: URL, _ read: @escaping @MainActor () throws -> Void
    ) {
        attempt(.songFileNotReadToChange(what, file: file)) { [weak self] in
            do {
                try read()
            } catch SongFile.Failure.damaged(let name) {
                self?.noteDamaged(what, keptAs: name, in: file.deletingLastPathComponent())
            }
        }
    }

    /// Says that `what`, one of a song's files, was damaged and set aside
    /// beside the song as `name`, found by work that went on without it:
    /// saving a take over a damaged list of takes, say. Show in Finder
    /// selects it in `folder`, the song's, when given.
    public func noteDamaged(_ what: String, keptAs name: String, in folder: URL? = nil) {
        damaged.add(.init(what: what, name: name, folder: folder))
    }
}

/// Who practices, as a failure is said.
extension LibraryProblems {
    /// `owner` practices now, nil while nobody does: the app's people
    /// model says so as each switch of who's practicing builds for them.
    /// What failed for someone else is said with their name from now on;
    /// a read that failed for someone else goes, as what it read into has
    /// gone with the switch; and what waited for `owner` is said again.
    public func personSwitched(to owner: Owner?) {
        practicing = owner
        let isGone = { (failed: Failed) in
            failed.problem.kind == .notRead && failed.problem.owner.map { $0 != owner } == true
        }
        if failed.contains(where: isGone) { failed.removeAll(where: isGone) }
        let isTheirsWaiting = { (failed: Failed) in failed.waits && failed.problem.owner == owner }
        guard failed.contains(where: isTheirsWaiting) else { return }
        failed = failed.map { failed in
            var said = failed
            if isTheirsWaiting(failed) { said.waits = false }
            return said
        }
    }

    /// `owner`, renamed: what failed for them is said with the name they
    /// have now.
    public func personRenamed(_ owner: Owner) {
        let isTheirs = { (failed: Failed) in failed.problem.owner == owner }
        guard failed.contains(where: isTheirs) else { return }
        failed = failed.map { failed in
            guard isTheirs(failed) else { return failed }
            var renamed = failed
            renamed.problem = failed.problem.owned(by: owner)
            return renamed
        }
    }

    /// The person `id` was removed: what failed for them goes with them,
    /// as there is nobody left to do it for.
    public func personRemoved(_ id: UUID) {
        let isGone = { (failed: Failed) in failed.problem.owner?.id == id }
        if failed.contains(where: isGone) { failed.removeAll(where: isGone) }
    }
}

/// A failure said as its owner's.
extension LibraryProblems.Problem {
    /// What to check when work that writes fails: a drive named only as an
    /// if, as most libraries are on the Mac itself.
    fileprivate static let freeSpace =
        "Check that your Mac has free space and, if your library is on an external drive, "
        + "that it's connected"

    /// What it was, said as its owner's: "your goal" as "Alex's goal",
    /// "start today's quiz" as "start today's quiz for Alex".
    fileprivate var whose: String {
        guard let owner else { return what }
        let words = what.split(separator: " ", omittingEmptySubsequences: false)
        guard words.contains(where: { $0 == "you" || $0 == "your" }) else {
            return "\(what) for \(owner.name)"
        }
        return words.map { word in
            switch word {
            case "your": "\(owner.name)'s"
            case "you": owner.name
            default: String(word)
            }
        }
        .joined(separator: " ")
    }

    /// It, as `owner`'s.
    func owned(by owner: LibraryProblems.Owner?) -> Self {
        var owned = self
        owned.owner = owner
        return owned
    }
}

/// What was done in the library that the person should know, said with
/// the files set aside while no failure is.
extension LibraryProblems {
    /// What was done, and where to find it in Finder.
    fileprivate struct Told {
        let sentence: String
        let urls: [URL]
    }

    /// Says `sentence`, what was done in the library that the person
    /// should know, with `urls` to show in Finder, until dismissed.
    public func tell(_ sentence: String, showing urls: [URL]) {
        told.append(Told(sentence: sentence, urls: urls))
    }

    /// The files set aside, then what was done; nil with neither.
    private var notes: String? {
        let notes = ([damaged.sentence] + told.map(\.sentence)).compactMap { $0 }
        return notes.isEmpty ? nil : notes.joined(separator: " ")
    }
}

/// Quitting while a save that failed waits for Try Again.
extension LibraryProblems {
    /// Whether quitting now would lose a save that failed and waits for
    /// Try Again, anyone's. A read that failed loses nothing, as the next
    /// launch reads again; nor does a change refused or work that isn't a
    /// save, which Try Again would only begin again.
    public var wouldLoseSaves: Bool { failed.contains(where: \.isLostAtQuit) }

    /// Tries every save that failed again, anyone's, as Quit does before
    /// it asks: one that fails again is said again, beginning "Still", or
    /// waits on for its owner. Returns whether all of them were saved.
    public func saveBeforeQuitting() -> Bool {
        let unsaved = failed.filter(\.isLostAtQuit)
        failed.removeAll(where: \.isLostAtQuit)
        var worked = false
        for item in unsaved {
            guard case .atOnce(let work) = item.work else {
                failed.append(item)
                continue
            }
            if attempt(item.problem, work, isAgain: true) {
                worked = true
            } else if item.waits, let index = failed.indices.last {
                failed[index].waits = true
            }
        }
        if worked { retriesThatWorked += 1 }
        return !wouldLoseSaves
    }

    /// What quitting now would lose, and what to do: "Still couldn't save
    /// Harbor Road's mix and speed and your goal. If you quit now, those
    /// changes are lost. Check…". Nil with nothing to lose.
    public var lostAtQuit: String? {
        let unsaved = failed.filter(\.isLostAtQuit)
        guard !unsaved.isEmpty else { return nil }
        let couldnt = unsaved.allSatisfy(\.isAgain) ? "Still couldn't" : "Couldn't"
        var whats: [String] = []
        for item in unsaved {
            let what = item.problem.owner == practicing ? item.problem.what : item.problem.whose
            if !whats.contains(what) { whats.append(what) }
        }
        let lost = whats.count == 1 ? "the change is lost" : "those changes are lost"
        return "\(couldnt) save \(whats.formatted(.list(type: .and))). If you quit now, \(lost). "
            + "\(Problem.freeSpace), then click Try Again."
    }
}
