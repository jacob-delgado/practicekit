import Foundation
import Journal
import Library

/// The app's one journal, made once by `PracticeKitApp`: whether it is
/// open (``JournalState``), and all one open journal holds, for every
/// window, Settings and the menu bar alike. A window keys its content by
/// ``generation``, so each open rebuilds every model on the journal opened.
///
/// It holds the journal's lock (``JournalLock``) for as long as the app
/// runs, from the first open that takes it. A failed save closes the
/// journal (``Journal/onClose``): every window then shows the journal
/// screen until Try Again opens it afresh.
@MainActor
@Observable
final class JournalHost {
    /// Whether the journal is open, and what its opening holds.
    private(set) var state: JournalState<OpenJournal> = .noLocation
    /// Goes up at every open, never back, so a window keyed by it builds
    /// anew on each journal, and a closed journal's late word is told from
    /// the open one's.
    private(set) var generation = 0
    /// Goes up at each Try Again, so the journal screen says each one that
    /// fails.
    private(set) var tries = 0
    /// The app's own folder, where its journal's lock is kept; nil without
    /// one.
    @ObservationIgnored private let folder: URL?
    @ObservationIgnored private var lock: JournalLock?
    /// The parts of the app that follow who's practicing outside any
    /// window: the metronome, the pedals and the tuner, joined to each
    /// journal's people as it opens.
    @ObservationIgnored private let appWideParts: [any PersonSwitchParticipant]

    /// Opens the journal, joining `appWideParts` to its people.
    init(appWideParts: [any PersonSwitchParticipant]) {
        folder = Self.appFolder()
        self.appWideParts = appWideParts
        state = .launch(in: folder) { open(lockingIn: $0) }
    }

    #if DEBUG
        /// A host in `state`, for a preview: it opens nothing, and Try
        /// Again does nothing.
        init(previewing state: JournalState<OpenJournal>) {
            folder = nil
            appWideParts = []
            self.state = state
        }
    #endif

    /// What one open journal holds, while it is open.
    var opened: OpenJournal? { state.opened }

    /// Try Again: opens a journal that isn't open.
    func tryAgain() {
        guard let folder else { return }
        tries += 1
        state = state.tryAgain { open(lockingIn: folder) }
    }

    /// Opens the journal afresh in the library chosen now: it is kept in
    /// the library's folder.
    func libraryChanged() {
        guard let folder else { return }
        state = state.reopened { open(lockingIn: folder) }
    }

    /// The journal of `opening` closed after a failed save; one closed
    /// since another opened changes nothing.
    private func journalClosed(_ opening: Int) {
        guard opening == generation else { return }
        state = state.journalClosed()
    }

    /// Takes the lock in `folder` if this run doesn't hold it yet, then
    /// opens the library's journal.
    private func open(lockingIn folder: URL) -> Result<OpenJournal, JournalProblem> {
        if lock == nil {
            do {
                lock = try JournalLock.take(in: folder)
            } catch .heldElsewhere {
                return .failure(.openElsewhere)
            } catch {
                return .failure(.couldNotOpen)
            }
        }
        let library = OpenLibrary.current()
        let journal: Journal
        do {
            journal = try Journal(
                url: Journal.url(inLibrary: library.location.folder),
                beforeSaving: Self.beforeSaving)
        } catch {
            return .failure(.couldNotOpen)
        }
        generation += 1
        let opening = generation
        journal.onClose = { [weak self] in self?.journalClosed(opening) }
        let opened = OpenJournal(journal, on: library)
        for part in appWideParts { opened.people.join(part) }
        tidy(journal, problems: library.problems)
        #if DEBUG
            UITestJournal.setUp(opened, on: library)
        #endif
        return .success(opened)
    }

    /// What opening the journal puts right from earlier runs.
    private func tidy(_ journal: Journal, problems: LibraryProblems) {
        // A session left open when the app quit or crashed ends as
        // interrupted, keeping what was practiced. Only those started
        // before this opening, even when tried again later: no window has
        // started one yet.
        let opened = Date.now
        problems.attempt(.notTidied("the session left open when PracticeKit last quit")) {
            try journal.endUnfinishedSessions(startedBefore: opened)
        }
    }

    /// What runs before each save: nothing, but under a UI test that asks
    /// for a save that fails.
    private static var beforeSaving: @MainActor () throws -> Void {
        #if DEBUG
            UITestJournal.failSaveIfAsked
        #else
            {}
        #endif
    }

    /// The app's own folder: in Application Support, named for this
    /// build's bundle identifier, so Release and Debug keep theirs apart.
    /// A UI test's launch keeps its own, in its library's folder, which the
    /// test's sweep removes. Nil without a bundle identifier.
    private static func appFolder() -> URL? {
        #if DEBUG
            if let library = UITestLibrary.folder {
                return library.appending(path: ".application-support", directoryHint: .isDirectory)
            }
        #endif
        guard let identifier = Bundle.main.bundleIdentifier else { return nil }
        return URL.applicationSupportDirectory.appending(
            path: identifier, directoryHint: .isDirectory)
    }
}
