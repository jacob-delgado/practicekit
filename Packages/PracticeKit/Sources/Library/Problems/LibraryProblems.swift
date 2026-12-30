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
    enum Work {
        case atOnce(@MainActor () throws -> Void)
        case begunAgain(@MainActor () -> Void)
    }

    /// Whether a failure is said: put away, it stays unsaid, but a save
    /// that failed is kept all the same, for Quit to try and ask about.
    enum Hearing {
        case said
        /// Unsaid until its owner practices: dismissed while someone else
        /// did.
        case waitsForOwner
        /// A save that failed, dismissed by the one it is for.
        case putAway
    }

    struct Failed {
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
        /// How its work failed in the journal, as what it threw says; nil
        /// when it didn't.
        var journalFailure: JournalFailure?
        /// Why its work failed, as far as a write's error says.
        var cause = FileWriteFailure.other
        /// The journal's opening its work was made under, counted, as work
        /// holds the journal it was given (``journalClosed()``).
        var opening: Int

        func sentence(practicing: Owner?) -> String {
            if isRefused {
                // Named, as the banner shows in every window and stays: "this
                // change" would point at nothing, or, after another's Try
                // Again, at it. Never "Still", as nothing tries it again.
                let couldnt = problem.sentence(again: false, practicing: practicing)
                let named = couldnt.hasSuffix(".") ? String(couldnt.dropLast()) : couldnt
                return "\(named), and trying again won't help."
            }
            return worded?.sentence(again: isAgain)
                ?? problem.sentence(again: isAgain, practicing: practicing)
        }

        var advice: String {
            if isRefused { return "Everything saved before it is safe." }
            return worded?.advice(for: problem) ?? problem.advice(after: cause)
        }

        /// What to do, then Try Again, as leaving says it: a take's names
        /// its folder or drive.
        var whatToDo: String {
            worded?.whatToDo(for: problem) ?? Problem.whatToDo(after: cause)
        }

        /// The drive to free space on: the one a take filled, or the Mac's
        /// own, which holds the practice history and the app's settings.
        var spaceToFree: LibraryLocation.Disk? {
            guard let worded else { return cause == .diskFull ? .startup : nil }
            return worded.spaceToFree
        }

        /// What `saves`, said together, advise: what each does, when they
        /// advise alike; else every check, for `latest`, the one named.
        static func advice(sharedBy saves: [Failed], latest: Failed) -> String {
            let advised = Set(saves.map(\.advice))
            guard advised.count == 1, let shared = advised.first else {
                return latest.problem.advice(after: .other)
            }
            return shared
        }

        /// What to do for each of `saves`, when they ask alike; else every
        /// check.
        static func whatToDo(sharedBy saves: [Failed]) -> String {
            let asked = Set(saves.map(\.whatToDo))
            guard asked.count == 1, let shared = asked.first else {
                return Problem.whatToDo(after: .other)
            }
            return shared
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

        /// Whether it is a save that failed, said as what it saves: none of
        /// it saved, and no folder named in place of it.
        var isPlainSave: Bool { isFailedSave && worded?.sentence(again: isAgain) == nil }

        /// Whether it is work the library or a song does again, unasked,
        /// as it next opens: nothing the person did.
        var isTidy: Bool {
            if case .notTidied = problem.kind { true } else { false }
        }
    }

    /// Work that failed, by when each first failed, oldest first; a read,
    /// or a save of a subject, only once, its latest.
    var failed: [Failed] = []
    /// How many failures have been said, each counted as it first failed.
    private var failuresCounted = 0
    /// What failed and is said, oldest first: all but what waits for its
    /// owner or was put away.
    private var said: [Failed] { failed.filter { $0.hearing == .said } }
    /// The failure the notice names: the latest said that Try Again does;
    /// else the latest change the journal refused, which nothing can
    /// make, so "trying again won't help" is never said beside a Try
    /// Again that would; else work the library or a song does again on
    /// its own as it next opens, which loses nothing. While nobody
    /// practices, the people not read come first: Record points at them,
    /// and they say why the notice can't be put away (``canDismiss``).
    private var named: Failed? {
        if practicing == nil, let people = said.last(where: \.problem.isPeopleNotRead) {
            return people
        }
        let redone = said.filter { !$0.isRefused }
        return redone.last { !$0.isTidy } ?? said.last { !$0.isTidy } ?? redone.last
            ?? said.last
    }
    /// Who practices, nil while nobody does: what failed for someone else
    /// is said with their name.
    private(set) var practicing: Owner?
    /// The people removed, by ID, until they're read among the people
    /// again: what fails for them later, work that ended as they went, is
    /// never said, so nothing is done again for someone no longer here.
    private var removedOwners: Set<UUID> = []
    /// How many times Try Again got work done, counted: what it saved may
    /// be for screens made before, so a window reads its own again on each.
    public internal(set) var retriesThatWorked = 0
    /// Work Try Again began anew through its caller and not yet attempted,
    /// each with the failure it tries again: if it fails, it is that
    /// failure still, said beginning "Still".
    private var begunAgain: [Problem: Failed] = [:]

    /// What was done, each said until dismissed.
    private var told: [Told] = []

    /// How an error work threw failed in the journal, nil when it isn't
    /// one of the journal's.
    public enum JournalFailure: Sendable {
        /// The journal refused the change as invalid, and would again:
        /// nothing of it was kept, and the journal carries on.
        case refusedAsInvalid
        /// What the journal derives from a person's history is being
        /// updated: a read of it waits for the update, as its page does;
        /// work that saves is said, with Try Again.
        case updating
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
    /// failed); with none, what was done.
    public var message: String? {
        guard let latest = named else { return notes }
        guard latest.isPlainSave else {
            return latest.sentence(practicing: practicing) + " " + latest.advice
        }
        // Every save Try Again makes, as Quit names them.
        let saves = said.filter(\.isPlainSave)
        return sentence(naming: saves) + " " + Failed.advice(sharedBy: saves, latest: latest)
    }

    /// Failed `saves` in a sentence, beginning "Still" when each failed
    /// again: "Still couldn't save Harbor Road's key name, mix, speed and
    /// Key and your goal."
    func sentence(naming saves: [Failed]) -> String {
        let couldnt = saves.allSatisfy(\.isAgain) ? "Still couldn't" : "Couldn't"
        let names = Problem.names(of: saves.map(\.problem), practicing: practicing)
        return "\(couldnt) save \(names.formatted(.list(type: .and)))."
    }

    /// What to show in Finder, as what's said is there: the folders of the
    /// library that couldn't be opened, or what was told of; none
    /// otherwise.
    public var toShowInFinder: [URL] {
        guard let latest = named else { return told.flatMap(\.urls) }
        return latest.worded?.urls ?? []
    }

    /// The drive to free space on, as what's said asks: one a take
    /// couldn't be saved on, or the Mac, for work kept there that filled
    /// it; nil otherwise.
    public var spaceToFree: LibraryLocation.Disk? {
        guard let latest = named, !latest.isRefused else { return nil }
        // Saves said together free one drive only when each filled it.
        let saves = latest.isPlainSave ? said.filter(\.isPlainSave) : [latest]
        guard let disk = latest.spaceToFree, saves.allSatisfy({ $0.spaceToFree == disk }) else {
            return nil
        }
        return disk
    }

    /// Whether the notice offers Try Again: what it names can be done
    /// again, not a change the journal refused, which it would refuse
    /// again. Work the library does again on its own, said beside such a
    /// change, waits for the library's next opening.
    public var canTryAgain: Bool { named.map { !$0.isRefused } ?? false }

    /// Runs `work`. If it throws, says `problem` and keeps `work` to try
    /// again. A read, or a save of a subject, replaces an earlier failure
    /// of the same problem, which it fixes if it works; any other failed
    /// save is kept until it is saved.
    /// Returns whether it worked, for a caller that must not keep stale
    /// data.
    @discardableResult
    public func attempt(
        _ problem: Problem, _ work: @escaping @MainActor () throws -> Void
    ) -> Bool {
        attempt(problem, work, retrying: nil)
    }

    /// Runs `work`, the work of the failure `earlier` when it tries that
    /// again, which, failing again, it still is.
    @discardableResult
    func attempt(
        _ problem: Problem, _ work: @escaping @MainActor () throws -> Void,
        retrying earlier: Failed?
    ) -> Bool {
        let begun = earlier.map { begin(retrying: $0) } ?? beginAfresh(problem)
        clear(problem)
        do {
            try work()
            return true
        } catch {
            say(problem, failedWith: error, work: .atOnce(work), begun: begun)
            return false
        }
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
        say(problem, failedWith: error, work: .atOnce(retry), begun: begin(retrying: nil))
    }

    /// Says `problem`, whose work failed with `error`, as the loss `id`
    /// leaving knew it as while the work went on (a take still being
    /// saved, ``LeavingQuestion/takesSaving``), so one the person accepted
    /// losing then isn't asked about again. Try Again runs `retry`.
    public func say(
        _ problem: Problem, as id: UUID, failedWith error: any Error,
        retry: @escaping @MainActor () throws -> Void
    ) {
        say(problem, failedWith: error, work: .atOnce(retry), begun: begin(retrying: nil, as: id))
    }

    /// Says `problem`, whose `work`, `begun` as it was, failed with
    /// `error`: when it tried a failure again, beginning "Still", in that
    /// failure's place.
    private func say(_ problem: Problem, failedWith error: any Error, work: Work, begun: Begun) {
        clear(problem)
        // A read for someone not practicing read into screens nobody sees.
        if problem.isRead, let owner = problem.owner, owner != practicing { return }
        if let owner = problem.owner, removedOwners.contains(owner.id) { return }
        let journalFailure = journalFailure((error as? any WordedFailure)?.underlyingError ?? error)
        // Nothing failed: a read waits for the journal's update, as its
        // page does, and reads again as the page shows once more. Work
        // that saves is said, as nothing redoes it.
        if problem.isRead, journalFailure == .updating { return }
        // Nothing can do it: the journal's screen says what it lost, and
        // work made under a journal since closed holds that journal.
        let isClosed = isJournalClosed || begun.opening < journalOpenings
        if isClosed, Failed.isJournals(problem, journalFailure) { return }
        let earlier = begun.earlier
        keep(
            Failed(
                id: begun.id, firstFailed: earlier?.firstFailed ?? countFailure(),
                problem: problem, work: work, worded: error as? any WordedFailure,
                isAgain: earlier != nil, journalFailure: journalFailure,
                cause: FileWriteFailure(error), opening: begun.opening))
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
    func keep(_ item: Failed) {
        let place = failed.firstIndex { $0.firstFailed > item.firstFailed }
        failed.insert(item, at: place ?? failed.endIndex)
    }

    /// Redoes every failed work said, the person's saves first, then the
    /// rest, each oldest first; what fails again is said again, beginning
    /// "Still", in its place, so the notice names what it named before.
    /// Each is taken out only as it is redone. Work that waits on other
    /// work is begun anew by its caller, and said when it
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
                if attempt(item.problem, work, retrying: item) { worked = true }
            case .begunAgain(let begin): beginAgain(item, begin)
            }
        }
    }

    /// Begins `item`'s work anew through its caller, with `begin`: until
    /// it begins, it is kept, so a caller gone, which begins nothing,
    /// leaves it lost, never unsaid (``wouldLoseSaves``).
    func beginAgain(_ item: Failed, _ begin: @MainActor () -> Void) {
        begunAgain[item.problem] = item
        begin()
    }

    /// The saves begun again through their callers that haven't begun.
    var begunAgainSaves: [Failed] { begunAgain.values.filter(\.isFailedSave) }

    /// Whether what is said can be put away: not while nobody practices
    /// as the people couldn't be read, since its Try Again is the way to
    /// read them.
    public var canDismiss: Bool {
        !(practicing == nil && said.contains { $0.problem.isPeopleNotRead })
    }

    /// Stops saying what is said: the failures and the work that failed,
    /// or, once none is left, what was told, so it, behind a failure, is
    /// still said before it is forgotten.
    /// A save that failed is put away, not forgotten: Quit still tries it
    /// and asks. A change the journal refused that the notice hasn't
    /// named stays, to be said next: nothing else tells the person it
    /// wasn't kept. What failed for someone not practicing isn't the one
    /// practicing's to put away: it waits, unsaid, until they practice. A
    /// journal that didn't open stays said.
    public func dismiss() {
        guard canDismiss else { return }
        guard !said.isEmpty else {
            told = []
            return
        }
        let shown = named?.id
        failed = failed.compactMap { failed in
            guard failed.hearing == .said else { return failed }
            var unsaid = failed
            if let owner = failed.problem.owner, owner != practicing {
                unsaid.hearing = .waitsForOwner
            } else if failed.isRefused, failed.id != shown {
                return failed
            } else if failed.isFailedSave {
                unsaid.hearing = .putAway
            } else {
                return nil
            }
            return unsaid
        }
    }
}

/// Work as it began.
extension LibraryProblems {
    /// What work is as it begins, kept for its failure: the failure it
    /// tries again, if any, the ID its failure is said as, and the
    /// journal's opening it holds throughout.
    fileprivate struct Begun {
        let id: UUID
        let earlier: Failed?
        let opening: Int
    }

    /// Work beginning: as `earlier` again, under the opening that was
    /// made under, else as `id` or a new failure, under the journal
    /// open now. Taken before the work, never once it fails: a journal
    /// that closes and the next that opens meanwhile would pass for the
    /// one it holds.
    fileprivate func begin(retrying earlier: Failed?, as id: UUID? = nil) -> Begun {
        Begun(
            id: id ?? earlier?.id ?? UUID(), earlier: earlier,
            opening: earlier?.opening ?? journalOpenings)
    }

    /// Work beginning that tries no failure again: a read of `problem`
    /// Try Again said again ("Still"), as the window reads its screens
    /// anew once Try Again got work done (``retriesThatWorked``), is
    /// that failure still, in its place, under the journal open now;
    /// anything else is a new failure.
    fileprivate func beginAfresh(_ problem: Problem) -> Begun {
        guard problem.isRead,
            let still = failed.last(where: { $0.isAgain && $0.problem == problem })
        else { return begin(retrying: nil) }
        return Begun(id: still.id, earlier: still, opening: journalOpenings)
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
        let begun =
            begunAgain.removeValue(forKey: problem).map { begin(retrying: $0) }
            ?? beginAfresh(problem)
        clear(problem)
        do {
            try await work()
            return true
        } catch {
            say(problem, failedWith: error, work: .begunAgain(beginAgain), begun: begun)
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
        let begun =
            begunAgain.removeValue(forKey: problem).map { begin(retrying: $0) }
            ?? beginAfresh(problem)
        clear(problem)
        do {
            return try read()
        } catch {
            say(problem, failedWith: error, work: .begunAgain(readAgain), begun: begun)
            return nil
        }
    }
}

/// Who practices, as a failure is said.
extension LibraryProblems {
    /// `owner` practices now, nil while nobody does: the app's people
    /// model says so as each switch of who's practicing builds for them.
    /// What failed for someone else is said with their name from now on;
    /// a read that failed for someone else goes, as what it read into has
    /// gone with the switch; so does a note for someone else alone; and
    /// what waited for `owner` is said again.
    public func personSwitched(to owner: Owner?) {
        practicing = owner
        let isSomeoneElses = { (note: Told) in note.owner.map { $0 != owner } == true }
        if told.contains(where: isSomeoneElses) { told.removeAll(where: isSomeoneElses) }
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
    }

    /// The people were read, `present` among them: anyone removed before
    /// and among them again, restored from a backup under the ID they had,
    /// is one of the people, and what fails for them is said from now on.
    public func peopleRead(_ present: Set<UUID>) {
        removedOwners.subtract(present)
    }
}

/// What was done in the library that the person should know, said while
/// no failure is.
extension LibraryProblems {
    /// What was done, and where to find it in Finder.
    fileprivate struct Told {
        let sentence: String
        let urls: [URL]
        /// Whom alone it is for, nil for everyone.
        let owner: Owner?
    }

    /// Says `sentence`, what was done in the library that the person
    /// should know, with `urls` to show in Finder, until dismissed.
    public func tell(_ sentence: String, showing urls: [URL]) {
        told.append(Told(sentence: sentence, urls: urls, owner: nil))
    }

    /// Says `sentence`, a note for `owner` alone
    /// (``PersonProblems/tell(_:)``): once however often it is told, and
    /// until someone else is chosen.
    func tell(_ sentence: String, for owner: Owner?) {
        let isSaid = told.contains { $0.sentence == sentence && $0.owner == owner }
        guard !isSaid else { return }
        told.append(Told(sentence: sentence, urls: [], owner: owner))
    }

    /// What was done; nil with nothing.
    private var notes: String? {
        told.isEmpty ? nil : told.map(\.sentence).joined(separator: " ")
    }
}
