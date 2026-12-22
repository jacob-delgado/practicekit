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
    /// Work to redo: done at once, or begun anew by its caller, as work
    /// that waits on work away from the main actor (a window's list of
    /// songs) is, so a newer attempt the caller begins gives it up.
    private enum Work {
        case atOnce(@MainActor () throws -> Void)
        case begunAgain(@MainActor () -> Void)
    }

    /// Whether a failure is said: put away, it stays unsaid, but a save
    /// that failed is kept all the same, for Quit to try and ask about.
    private enum Hearing {
        case said
        /// Unsaid until its owner practices: dismissed while someone else
        /// did.
        case waitsForOwner
        /// A save that failed, dismissed by the one it is for.
        case putAway
    }

    private struct Failed {
        /// Which failure it is, kept as it is tried again and fails again,
        /// said "Still": leaving asks again only about a failure it hasn't
        /// asked about, whatever the words, and a save that fails anew is
        /// another, though it is named alike (a second take of a song).
        let id: UUID
        /// When it first failed, counted among every failure: kept, as
        /// `id` is, through each try, so it keeps its place, and the
        /// notice names what it named before, whatever order Try Again
        /// redid the work in.
        let firstFailed: Int
        var problem: Problem
        let work: Work
        /// What the work threw to be said in words of its own, when it
        /// did: what it saved before it failed, the folders a read of the
        /// library couldn't open, a removed person's takes not deleted.
        var worded: (any WordedFailure)?
        /// Whether it failed when tried again.
        var isAgain = false
        /// Whether it is said, and why not when it isn't.
        var hearing = Hearing.said
        /// What a save of the whole of its subject would have written,
        /// when its caller keeps it: a screen opened on the subject again
        /// shows it.
        var unsaved: (any Sendable)?
        /// How its work failed in the journal, as what it threw says; nil
        /// when it didn't.
        var journalFailure: JournalFailure?
        /// The journal's opening its work was made under, counted, as work
        /// holds the journal it was given (``journalClosed()``).
        var opening: Int

        func sentence(practicing: Owner?) -> String {
            if isRefused {
                return "PracticeKit couldn't save this change, and trying again won't help."
            }
            return worded?.sentence(again: isAgain)
                ?? problem.sentence(again: isAgain, practicing: practicing)
        }

        var advice: String {
            if isRefused { return "Everything saved before it is safe." }
            return worded?.advice(for: problem) ?? problem.advice
        }

        /// Whether its work went through the journal: a read of it, or work
        /// that failed there. Its work holds that journal, so once the
        /// journal closes nothing can do it.
        var isJournals: Bool { Self.isJournals(problem, journalFailure) }

        /// Whether work said as `problem`, which failed in the journal as
        /// `journalFailure` says, went through the journal.
        static func isJournals(_ problem: Problem, _ journalFailure: JournalFailure?) -> Bool {
            journalFailure != nil || problem.kind == .notRead
        }

        /// Whether the journal refused its change as invalid: it would
        /// again, so nothing tries it again.
        var isRefused: Bool { journalFailure == .refusedAsInvalid }

        /// Whether it is a save that failed, which Try Again makes.
        var isFailedSave: Bool { problem.kind == .notSaved && !isRefused }

        /// Whether it is a change kept only until its song is left, as
        /// what was saved couldn't be read: nothing can save it.
        var isKeptUntilLeft: Bool { problem.kind == .refused(.lastsUntilLeft) }

        /// Whether leaving the library loses it: a save that failed, or a
        /// change kept only until its song is left.
        var isLostOnLeaving: Bool { isFailedSave || isKeptUntilLeft }

        /// Whether it is a save that failed, and nothing more: none of it
        /// saved, no folder named.
        var isPlainSave: Bool { isFailedSave && worded == nil }

        /// Whether it is work the library or a song does again, unasked,
        /// as it next opens: nothing the person did.
        var isTidy: Bool {
            if case .notTidied = problem.kind { true } else { false }
        }

        /// Whether it is a failed save of the whole of `subject`.
        func isWholeSave(of subject: AnyHashable) -> Bool {
            isFailedSave && problem.extent == .whole && problem.subject == subject
        }
    }

    /// Work that failed, by when each first failed, oldest first; a read,
    /// or a save of a subject, only once, its latest.
    private var failed: [Failed] = []
    /// How many failures have been said, each counted as it first failed.
    private var failuresCounted = 0
    /// What failed and is said, oldest first: all but what waits for its
    /// owner or was put away.
    private var said: [Failed] { failed.filter { $0.hearing == .said } }
    /// The failure the notice names: the latest said, passing over work
    /// the library or a song does again on its own, which loses nothing,
    /// unless nothing else is said, and over a change the journal refused,
    /// which nothing can make, until nothing Try Again does is said. While
    /// nobody practices, the people not read come first: Record points at
    /// them, and they say why the notice can't be put away
    /// (``canDismiss``).
    private var named: Failed? {
        if practicing == nil, let people = said.last(where: \.problem.isPeopleNotRead) {
            return people
        }
        let redone = said.filter { !$0.isRefused }
        return redone.last { !$0.isTidy } ?? redone.last ?? said.last
    }
    /// Who practices, nil while nobody does: what failed for someone else
    /// is said with their name.
    private var practicing: Owner?
    /// The people removed, by ID, until they're read among the people
    /// again: what fails for them later, work that ended as they went, is
    /// never said, so nothing is done again for someone no longer here.
    private var removedOwners: Set<UUID> = []
    /// How many times Try Again got work done, counted: what it saved may
    /// be for screens made before, so a window reads its own again on each.
    public private(set) var retriesThatWorked = 0
    /// Work Try Again began anew through its caller and not yet attempted,
    /// each with the failure it tries again: if it fails, it is that
    /// failure still, said beginning "Still".
    private var begunAgain: [Problem: Failed] = [:]

    /// The song files set aside, each said until dismissed: a person's
    /// own only to them (``heardDamaged``).
    private var damaged = DamagedSongFiles()

    /// The song files set aside said to the one practicing.
    private var heardDamaged: DamagedSongFiles { damaged.heard(by: practicing?.id) }

    /// What was done, each said until dismissed, after the files set aside.
    private var told: [Told] = []

    /// How an error work threw failed in the journal, nil when it isn't
    /// one of the journal's.
    public enum JournalFailure: Sendable {
        /// The journal refused the change as invalid, and would again:
        /// nothing of it was kept, and the journal carries on.
        case refusedAsInvalid
        /// Any other of the journal's failures.
        case other
    }

    /// How an error work threw failed in the journal.
    private let journalFailure: @MainActor (any Error) -> JournalFailure?
    /// Whether the journal is closed, from a failed save until it opens
    /// again: what fails in it meanwhile isn't kept.
    @ObservationIgnored private var isJournalClosed = false
    /// How many times a journal has opened, the latest the one open now.
    @ObservationIgnored private var journalOpenings = 0

    /// Nothing has gone wrong. `journalFailure` says how an error work
    /// threw failed in the journal, nil when it isn't one of the
    /// journal's, which Library can't name, as the journal is kept in a
    /// module of its own.
    public init(
        journalFailure: @escaping @MainActor (any Error) -> JournalFailure? = { _ in nil }
    ) {
        self.journalFailure = journalFailure
    }

    /// What to tell the person, or nil when all is well: the latest
    /// failure, by when each first failed, and what to do about it (work
    /// the library or a song does again on its own only when nothing else
    /// failed); with none, the files set aside and what was done.
    public var message: String? {
        guard let latest = named else { return notes }
        guard latest.isPlainSave else {
            return latest.sentence(practicing: practicing) + " " + latest.advice
        }
        // Every save Try Again makes, as Quit names them.
        return sentence(naming: said.filter(\.isPlainSave)) + " " + latest.advice
    }

    /// More on what's said, for its help: the names damaged files set
    /// aside were kept under, while they are said; nil otherwise.
    public var help: String? {
        said.isEmpty ? heardDamaged.help : nil
    }

    /// What to show in Finder, as what's said is there: the folders of the
    /// library that couldn't be opened, the song file that couldn't be
    /// read, or the damaged files set aside and what was told of; none
    /// otherwise.
    public var toShowInFinder: [URL] {
        guard let latest = named else { return heardDamaged.urls + told.flatMap(\.urls) }
        if let urls = latest.worded?.urls, !urls.isEmpty { return urls }
        return latest.problem.songFile.map { [$0] } ?? []
    }

    /// Whether trying again could help: there is failed work to redo, not
    /// only changes the journal refused.
    public var canTryAgain: Bool { said.contains { !$0.isRefused } }

    /// Runs `work`. If it throws, says `problem` and keeps `work` to try
    /// again, and `unsaved`, what it would have written, for a screen
    /// opened on its subject again (``unsaved(of:)``). A read, or a save
    /// of a subject, replaces an earlier failure of the same problem,
    /// which it fixes if it works; any other failed save is kept until it
    /// is saved.
    /// Returns whether it worked, for a caller that must not keep stale
    /// data.
    @discardableResult
    public func attempt(
        _ problem: Problem, keeping unsaved: (any Sendable)? = nil,
        _ work: @escaping @MainActor () throws -> Void
    ) -> Bool {
        attempt(problem, work, retrying: nil, keeping: unsaved)
    }

    /// Runs `work`, the work of the failure `earlier` when it tries that
    /// again, which, failing again, it still is.
    @discardableResult
    private func attempt(
        _ problem: Problem, _ work: @escaping @MainActor () throws -> Void,
        retrying earlier: Failed?, keeping unsaved: (any Sendable)? = nil
    ) -> Bool {
        clear(problem)
        let id = earlier?.id ?? UUID()
        do {
            try work()
            return true
        } catch {
            say(problem, failedWith: error, work: .atOnce(work), as: id, retrying: earlier)
            if let unsaved, let index = failed.firstIndex(where: { $0.id == id }) {
                failed[index].unsaved = unsaved
            }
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
        let isReplaced = { (earlier: Failed) in problem.standsIn(for: earlier.problem) }
        if failed.contains(where: isReplaced) { failed.removeAll(where: isReplaced) }
    }

    /// Says `problem`, whose work failed with `error` away from here (a
    /// take saved off the main actor as the app quits); Try Again runs
    /// `retry`.
    public func say(
        _ problem: Problem, failedWith error: any Error,
        retry: @escaping @MainActor () throws -> Void
    ) {
        say(problem, failedWith: error, work: .atOnce(retry), as: UUID(), retrying: nil)
    }

    /// Says `problem`, whose work failed with `error`, as the loss `id`
    /// leaving knew it as while the work went on (a take still being
    /// saved, ``LeavingQuestion/takesSaving``), so one the person accepted
    /// losing then isn't asked about again. Try Again runs `retry`.
    public func say(
        _ problem: Problem, as id: UUID, failedWith error: any Error,
        retry: @escaping @MainActor () throws -> Void
    ) {
        say(problem, failedWith: error, work: .atOnce(retry), as: id, retrying: nil)
    }

    /// Says `problem`, whose `work` failed with `error`, as the failure
    /// `id`: when it tries `earlier` again, beginning "Still", in that
    /// failure's place.
    private func say(
        _ problem: Problem, failedWith error: any Error, work: Work, as id: UUID,
        retrying earlier: Failed?
    ) {
        clear(problem)
        // A read for someone not practicing read into screens nobody sees.
        if problem.isRead, let owner = problem.owner, owner != practicing { return }
        if let owner = problem.owner, removedOwners.contains(owner.id) { return }
        let journalFailure = journalFailure(error)
        let opening = earlier?.opening ?? journalOpenings
        // Nothing can do it: the journal's screen says what it lost, and
        // work made under a journal since closed holds that journal.
        let isClosed = isJournalClosed || opening < journalOpenings
        if isClosed, Failed.isJournals(problem, journalFailure) { return }
        keep(
            Failed(
                id: id, firstFailed: earlier?.firstFailed ?? countFailure(), problem: problem,
                work: work, worded: error as? any WordedFailure, isAgain: earlier != nil,
                journalFailure: journalFailure, opening: opening))
    }

    /// The journal closed on a failed save: forgets its reads and the
    /// work that failed in it, which holds the journal that closed, and
    /// keeps none that fails there until a journal opens. What failed
    /// otherwise stays, but its work may write to the journal after (a
    /// tab's file, then the journal's note of it): tried again under the
    /// next journal, what fails in one failed in this one, and goes.
    public func journalClosed() {
        isJournalClosed = true
        forgetJournals()
    }

    /// A journal opened: forgets what failed in the one before, which
    /// this one never does (``journalClosed()``).
    public func journalOpened() {
        isJournalClosed = false
        journalOpenings += 1
        forgetJournals()
    }

    private func forgetJournals() {
        if failed.contains(where: \.isJournals) { failed.removeAll(where: \.isJournals) }
        if begunAgain.values.contains(where: \.isJournals) {
            begunAgain = begunAgain.filter { !$0.value.isJournals }
        }
    }

    /// Counts a failure said for the first time: the latest yet.
    private func countFailure() -> Int {
        failuresCounted += 1
        return failuresCounted
    }

    /// Keeps `item` in its place among the failures: by when it first
    /// failed.
    private func keep(_ item: Failed) {
        let place = failed.firstIndex { $0.firstFailed > item.firstFailed }
        failed.insert(item, at: place ?? failed.endIndex)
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
        keep(
            Failed(
                id: UUID(), firstFailed: countFailure(), problem: problem,
                work: .atOnce(readAgain), opening: journalOpenings))
    }

    /// Redoes every failed work said, the person's saves first, then the
    /// rest, each oldest first; what fails again is said again, beginning
    /// "Still", in its place, so the notice names what it named before.
    /// Each is taken out only as it is redone, so work that saves what a
    /// song works out as it opens, redone after, finds the person's save
    /// written or waiting, never gone (``isSaveWaiting(of:)``). Work that
    /// waits on other work is begun anew by its caller, and said when it
    /// ends; what waits for its owner to practice waits on, and a change
    /// the journal refused stays said, as nothing can make it.
    public func tryAgain() {
        let redone = said.filter { !$0.isRefused }
        let redo = redone.filter(\.isFailedSave) + redone.filter { !$0.isFailedSave }
        var worked = false
        defer { if worked { retriesThatWorked += 1 } }
        for item in redo {
            failed.removeAll { $0.id == item.id }
            switch item.work {
            case .atOnce(let work):
                let retried = attempt(
                    item.problem.retried, work, retrying: item, keeping: item.unsaved)
                if retried { worked = true }
            case .begunAgain(let begin):
                begunAgain[item.problem] = item
                begin()
            }
        }
    }

    /// Whether what is said can be put away: not while nobody practices
    /// as the people couldn't be read, since its Try Again is the way to
    /// read them.
    public var canDismiss: Bool {
        !(practicing == nil && said.contains { $0.problem.isPeopleNotRead })
    }

    /// Stops saying what is said: the failures and the work that failed,
    /// or, once none is left, the song files set aside and what was told,
    /// so either, behind a failure, is still said before it is forgotten.
    /// A save that failed is put away, not forgotten: Quit still tries it
    /// and asks. What failed for someone not practicing isn't the one
    /// practicing's to put away: it waits, unsaid, until they practice. A
    /// journal that didn't open stays said.
    public func dismiss() {
        guard canDismiss else { return }
        guard !said.isEmpty else {
            damaged.forget(heardBy: practicing?.id)
            told = []
            return
        }
        failed = failed.compactMap { failed in
            guard failed.hearing == .said else { return failed }
            var unsaid = failed
            if let owner = failed.problem.owner, owner != practicing {
                unsaid.hearing = .waitsForOwner
            } else if failed.isLostOnLeaving {
                unsaid.hearing = .putAway
            } else {
                return nil
            }
            return unsaid
        }
    }
}

/// A screen opening on a subject whose save waits for Try Again.
extension LibraryProblems {
    /// What the failed save of the whole of `subject` waiting for Try
    /// Again would have written: what a screen opened on it again shows,
    /// as the notice says what wasn't saved is kept while PracticeKit is
    /// open. Nil when none waits, or its caller kept nothing.
    public func unsaved(of subject: some Hashable) -> (any Sendable)? {
        failed.last { $0.isWholeSave(of: AnyHashable(subject)) }?.unsaved
    }

    /// Whether a failed save of the whole of `subject` waits for Try
    /// Again: a screen opened on it again changes nothing over it on its
    /// own, as that save would stand in for the person's.
    public func isSaveWaiting(of subject: some Hashable) -> Bool {
        failed.contains { $0.isWholeSave(of: AnyHashable(subject)) }
    }

    /// Saves again, with `work`, the failed save of the whole of
    /// `subject` waiting for Try Again, as a screen opened on it again
    /// shows `unsaved`, what it would have written: one that works is
    /// said no more; one that fails again stays as it was, said "Still"
    /// if it was said, and Try Again then saves through that screen.
    public func redoWaitingSave(
        of subject: some Hashable, keeping unsaved: any Sendable,
        _ work: @escaping @MainActor () throws -> Void
    ) {
        let subject = AnyHashable(subject)
        guard let index = failed.lastIndex(where: { $0.isWholeSave(of: subject) }) else { return }
        var item = failed.remove(at: index)
        // The screen's own work, made with the journal open now.
        item.opening = journalOpenings
        if attempt(item.problem, work, retrying: item, keeping: unsaved) {
            retriesThatWorked += 1
        } else if let again = failed.firstIndex(where: { $0.id == item.id }) {
            failed[again].hearing = item.hearing
        }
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
        let earlier = begunAgain.removeValue(forKey: problem)
        clear(problem)
        do {
            try await work()
            return true
        } catch {
            say(
                problem, failedWith: error, work: .begunAgain(beginAgain),
                as: earlier?.id ?? UUID(), retrying: earlier)
            return false
        }
    }
}

/// Reads whose value a screen shows.
extension LibraryProblems {
    /// Reads with `read` and returns what it read; nil when it threw,
    /// which says `problem`. Try Again calls `readAgain`, the screen's own
    /// read, which puts what it reads where the screen shows it; never
    /// `read` itself, whose value nothing would take.
    public func read<Value>(
        _ problem: Problem, readAgain: @escaping @MainActor () -> Void,
        _ read: @MainActor () throws -> Value
    ) -> Value? {
        let earlier = begunAgain.removeValue(forKey: problem)
        clear(problem)
        do {
            return try read()
        } catch {
            say(
                problem, failedWith: error, work: .begunAgain(readAgain),
                as: earlier?.id ?? UUID(), retrying: earlier)
            return nil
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
        songFileFailed(what, file: file, error, for: nil, retry: retry)
    }

    /// Says that reading `what`, one of a song's files, `file`, failed
    /// with `error`, for `owner`, whose own file it is, or nobody in
    /// particular.
    func songFileFailed(
        _ what: String, file: URL, _ error: any Error, for owner: Owner?,
        retry: @escaping @MainActor () throws -> Void
    ) {
        if case SongFile.Failure.damaged(let name) = error {
            return noteDamaged(what, keptAs: name, in: file.deletingLastPathComponent(), for: owner)
        }
        say(.songFileNotRead(what, file: file).owned(by: owner), failedWith: error, retry: retry)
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
        noteDamaged(what, keptAs: name, in: folder, for: nil)
    }

    /// Notes that `what` was damaged and set aside as `name` in `folder`,
    /// to say to `owner`, whose own file it was, alone; never for someone
    /// removed.
    func noteDamaged(_ what: String, keptAs name: String, in folder: URL?, for owner: Owner?) {
        if let owner, removedOwners.contains(owner.id) { return }
        damaged.add(.init(what: what, name: name, folder: folder, owner: owner?.id))
    }

    /// Says that the library's record of the people who were removed was
    /// damaged and set aside as `name` in `folder`, and begun anew.
    public func notePeopleRemovedDamaged(keptAs name: String, in folder: URL) {
        noteDamaged(DamagedSongFiles.peopleRemoved, keptAs: name, in: folder)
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
            failed.problem.isRead && failed.problem.owner.map { $0 != owner } == true
        }
        if failed.contains(where: isGone) { failed.removeAll(where: isGone) }
        let isTheirsWaiting = { (failed: Failed) in
            failed.hearing == .waitsForOwner && failed.problem.owner == owner
        }
        guard failed.contains(where: isTheirsWaiting) else { return }
        failed = failed.map { failed in
            var said = failed
            if isTheirsWaiting(failed) { said.hearing = .said }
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
    /// as there is nobody left to do it for, and so does what fails for
    /// them from now on, work that ended as they went (a take being saved).
    public func personRemoved(_ id: UUID) {
        removedOwners.insert(id)
        let isGone = { (failed: Failed) in failed.problem.owner?.id == id }
        if failed.contains(where: isGone) { failed.removeAll(where: isGone) }
        damaged.forget(ownedBy: id)
    }

    /// The people were read, `present` among them: anyone removed before
    /// and among them again, restored from a backup under the ID they had,
    /// is one of the people, and what fails for them is said from now on.
    public func peopleRead(_ present: Set<UUID>) {
        removedOwners.subtract(present)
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
        let notes = ([heardDamaged.sentence] + told.map(\.sentence)).compactMap { $0 }
        return notes.isEmpty ? nil : notes.joined(separator: " ")
    }
}

/// Leaving the library, by quitting or choosing another, while a save
/// that failed waits for Try Again.
extension LibraryProblems {
    /// What leaves the library behind, and with it what failed to save.
    public enum Leaving: Sendable {
        /// Quitting PracticeKit.
        case quitting
        /// Choosing another library folder, whose notice starts afresh.
        case choosingAnotherLibrary

        /// "If you quit now".
        var ifNow: String {
            switch self {
            case .quitting: "If you quit now"
            case .choosingAnotherLibrary: "If you choose another library now"
            }
        }
    }

    /// Whether leaving the library now would lose a change: a save that
    /// failed and waits for Try Again, anyone's, or a change kept only
    /// until its song is left. A read that failed loses nothing, as the
    /// next launch reads again; nor does a change refused and not made, or
    /// work that isn't a save, which Try Again would only begin again.
    public var wouldLoseSaves: Bool { failed.contains(where: \.isLostOnLeaving) }

    /// Tries every save that failed again, anyone's, put away or not, as
    /// leaving does before it asks: one that fails again is said again,
    /// beginning "Still", as the question names it, or waits on for its
    /// owner. Returns whether nothing would be lost now: a change kept
    /// until its song is left still would be.
    public func saveBeforeLeaving() -> Bool {
        let unsaved = failed.filter(\.isFailedSave)
        failed.removeAll(where: \.isFailedSave)
        var worked = false
        for item in unsaved {
            guard case .atOnce(let work) = item.work else {
                keep(item)
                continue
            }
            if attempt(item.problem, work, retrying: item, keeping: item.unsaved) {
                worked = true
            } else if item.hearing == .waitsForOwner,
                let again = failed.firstIndex(where: { $0.id == item.id })
            {
                failed[again].hearing = .waitsForOwner
            }
        }
        if worked { retriesThatWorked += 1 }
        return !wouldLoseSaves
    }

    /// The saves that failed, which `leaving` now would lose, and what to
    /// do: "Still couldn't save Harbor Road's tuning and your goal. If you
    /// quit now, these changes are lost. Check…", each by the failure it
    /// is, kept through every try. Nil with none.
    public func lost(by leaving: Leaving) -> LeavingQuestion.Lost? {
        let unsaved = failed.filter(\.isFailedSave)
        guard !unsaved.isEmpty else { return nil }
        let plain = unsaved.filter(\.isPlainSave)
        // A save that saved part of its work is said as the notice says it.
        let said =
            (plain.isEmpty ? [] : [sentence(naming: plain)])
            + unsaved.filter { !$0.isPlainSave }.map { $0.sentence(practicing: practicing) }
        return LeavingQuestion.Lost(
            said.joined(separator: " ")
                + " \(leaving.ifNow), \(Self.whatIsLost(of: unsaved)). \(Problem.freeSpace), "
                + "then click Try Again.",
            ids: Set(unsaved.map(\.id)))
    }

    /// The changes kept only until their song is left, which `leaving` now
    /// would lose and nothing can save, as what was saved before couldn't
    /// be read. Nil with none.
    public func keptUntilLeft(by leaving: Leaving) -> LeavingQuestion.Lost? {
        let kept = failed.filter(\.isKeptUntilLeft)
        guard !kept.isEmpty else { return nil }
        let (changes, lost) = kept.count == 1 ? ("change", "it's") : ("changes", "they're")
        let what = kept.map(\.problem.what).formatted(.list(type: .and))
        return LeavingQuestion.Lost(
            "Your \(changes) to \(what) couldn't be saved, as what was saved before couldn't "
                + "be read. \(leaving.ifNow), \(lost) lost.",
            ids: Set(kept.map(\.id)))
    }

    /// Stops keeping the changes over `files` that lasted until their song
    /// was left: it was, and they went with it.
    func forgetChangesKept(over files: [URL]) {
        let isGone = { (failed: Failed) in
            failed.isKeptUntilLeft
                && files.contains { AnyHashable($0) == failed.problem.subject }
        }
        if failed.contains(where: isGone) { failed.removeAll(where: isGone) }
    }

    /// What leaving loses of `unsaved`: the song as it was, when each is a
    /// song's, as a song is what the person sees again.
    private static func whatIsLost(of unsaved: [Failed]) -> String {
        let these = unsaved.count == 1 ? "this change" : "these changes"
        let songs = unsaved.compactMap(\.problem.songPart?.song)
        guard songs.count == unsaved.count else {
            return unsaved.count == 1 ? "the change is lost" : "these changes are lost"
        }
        var named: [String] = []
        for song in songs where !named.contains(song) { named.append(song) }
        return named.count == 1
            ? "\(named[0]) opens next time as it was before \(these)"
            : "\(named.formatted(.list(type: .and))) open next time as they were before \(these)"
    }

    /// Failed `saves` in a sentence, beginning "Still" when each failed
    /// again: "Still couldn't save Harbor Road's key name, mix, speed and
    /// Key and your goal."
    private func sentence(naming saves: [Failed]) -> String {
        let couldnt = saves.allSatisfy(\.isAgain) ? "Still couldn't" : "Couldn't"
        let names = Problem.names(of: saves.map(\.problem), practicing: practicing)
        return "\(couldnt) save \(names.formatted(.list(type: .and)))."
    }
}
