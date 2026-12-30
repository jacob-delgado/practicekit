import AppKit
import Journal
import Library

/// The app's one journal, made once by `PracticeKitApp`: whether it is
/// open (``JournalState``), and all one open journal holds, for every
/// window, Settings and the menu bar alike. A window keys its content by
/// ``generation``, so each open rebuilds every model on the journal opened.
///
/// The journal is kept in `Journal/`, in the app's own folder in
/// Application Support, apart from the library. The host holds the
/// journal's lock (``JournalLock``) for as long as the app runs, from the
/// first open that takes it. A failed save closes the journal
/// (``Journal/onClose``): every window then shows the journal screen until
/// Try Again opens it afresh.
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
    /// The notice that says the journal started afresh, while one is due
    /// and not yet dismissed (`StartedFreshNotices`).
    private(set) var notice: StartedFreshNotices.Notice?
    /// The started-fresh notices shown on this Mac that still hold, which
    /// Help › What Started Again tells again, in full, to anyone.
    private(set) var shownNotices: [StartedFreshNotices.Notice] = []
    /// What a write that closed the journal left for the journal screen to
    /// say, as the window that would have said it closed with the
    /// journal: a song's folder moved back from the Trash, or left there.
    /// Gone once the journal opens again.
    private(set) var afterClose: String?
    @ObservationIgnored private let notices = StartedFreshNotices(defaults: AppSettings.store)
    /// The app's own folder, where its journal and the journal's lock are
    /// kept; nil without one.
    @ObservationIgnored private let folder: URL?
    @ObservationIgnored private var lock: JournalLock?
    /// Each take's row, kept through the journal open, or waiting outside
    /// it, as a take finished as the journal closed is, for the next.
    @ObservationIgnored private let takeRows = TakeRows.onDisk()
    /// The preferences of whoever practices, bound to each journal as it
    /// opens and the first part of its switch (``OpenJournal``), let go
    /// as it closes.
    @ObservationIgnored private let preferences: PreferencesModel
    /// The parts of the app that follow who's practicing outside any
    /// window: the metronome, the pedals and the tuner, joined to each
    /// journal's people as it opens, those that keep what is the person's
    /// in it bound to it first (``JournalBound``).
    @ObservationIgnored private let appWideParts: [any PersonSwitchParticipant]

    /// Opens the journal, binding `preferences` to it and joining
    /// `appWideParts` to its people.
    init(preferences: PreferencesModel, appWideParts: [any PersonSwitchParticipant]) {
        folder = Self.appFolder()
        self.preferences = preferences
        self.appWideParts = appWideParts
        QuitSaves.shared.join(takeRows) { [weak self] in self?.tryAgain() }
        QuitSaves.shared.join(preferences)
        QuitSaves.shared.join(longWritesEnded: { [weak self] in
            await self?.opened?.journal.longWritesEnded()
        })
        shownNotices = notices.shownNotices
        state = .launch(in: folder) { open(lockingIn: $0) }
    }

    #if DEBUG
        /// A host in `state`, showing `notice`, for a preview: it opens
        /// nothing, and Try Again does nothing.
        init(
            previewing state: JournalState<OpenJournal>,
            notice: StartedFreshNotices.Notice? = nil,
            shown: [StartedFreshNotices.Notice] = []
        ) {
            folder = nil
            preferences = PreferencesModel()
            appWideParts = []
            self.state = state
            self.notice = notice
            shownNotices = shown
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

    /// Start Over, once the person confirmed it: the journal as it is,
    /// if it opens now, else a new one, the one that wouldn't open set
    /// aside beside it (`Journal.startingNew(in:)`). Only where the state
    /// offers it, in this build (``offersNewJournal``).
    func startNewJournal() {
        guard let folder, offersNewJournal else { return }
        tries += 1
        state = state.startingNew { open(lockingIn: folder, .startingNew) }
    }

    /// Whether Start Over is offered: a newer journal's only in Debug,
    /// where a branch build and a `main` build share one journal.
    var offersNewJournal: Bool {
        switch state.newJournalOffer {
        case .offered: true
        case .notOffered: false
        case .whereBuildsShareAJournal:
            #if DEBUG
                true
            #else
                false
            #endif
        }
    }

    /// The started-fresh notice was dismissed: it isn't due again
    /// (`StartedFreshNotices.shown(_:)`). Another due is shown at the next
    /// open.
    func noticeShown() {
        guard let notice else { return }
        notices.shown(notice)
        shownNotices = notices.shownNotices
        self.notice = nil
    }

    /// Opens the library's folder in Finder, where the earlier takes a
    /// started-fresh notice speaks of are, to listen to: the folder
    /// itself, its folders in view, as the account's steps begin there;
    /// not a history set aside, which only PracticeKit reads.
    func showLibraryInFinder() {
        let library = OpenLibrary.current().location.folder.path(percentEncoded: false)
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: library)
    }

    /// Shows in Finder what the journal screen speaks of: what stands in
    /// the way of the journal's folder; for a permission refused, the
    /// app's own folder, which holds the journal's and its lock; else the
    /// journal's folder, beside which a journal set aside is kept.
    func showInFinder() {
        guard let folder else { return }
        let shown =
            switch state {
            case .unavailable(.notOpened(.unavailable(.inTheWay(let item))), _),
                .unavailable(.saveFailed(.inTheWay(let item)), _):
                item
            // Its Get Info, applied to what it holds, sets the journal's
            // folder's and every file's, and the lock's beside them.
            case .unavailable(.notOpened(.unavailable(.noPermission)), _),
                .unavailable(.saveFailed(.noPermission), _):
                folder
            default: Self.journalFolder(in: folder)
            }
        NSWorkspace.shared.activateFileViewerSelecting([shown])
    }

    /// Opens the journal afresh for the library chosen now, so every
    /// window builds anew on it, and so does what an opening holds on the
    /// library: the takes of people removed.
    func libraryChanged() {
        guard let folder else { return }
        // The journal open now is replaced, not closed: its practice
        // history's update would go on writing, through a context of its
        // own, beside the journal opened afresh.
        opened?.practiceHistory.stop()
        preferences.saveNow()
        unbindParts()
        state = state.reopened { open(lockingIn: folder) }
    }

    /// Keeps `sentence` for the journal screen to say once the journal,
    /// closed by the write that failed, shows it. Only a write that closed
    /// the journal leaves one, so the screen of that close says it, and
    /// the next open forgets it.
    func sayAfterClose(_ sentence: String) {
        afterClose = sentence
    }

    /// The journal of `opening` closed after a failed save; one closed
    /// since another opened changes nothing.
    private func journalClosed(_ opening: Int) {
        guard opening == generation, let folder else { return }
        // The journal screen says the change it lost; nothing can do
        // what failed in it.
        OpenLibrary.current().problems.journalClosed()
        unbindParts()
        state = state.journalClosed(
            because: Journal.whyUnavailable(in: Self.journalFolder(in: folder)))
    }

    /// How a journal is opened.
    private enum Opening {
        /// As it is.
        case asItIs
        /// As it is if it opens, else a new one in its place.
        case startingNew
    }

    /// Takes the lock in `folder` if this run doesn't hold it yet, then
    /// opens the journal kept there, by `opening`.
    private func open(
        lockingIn folder: URL, _ opening: Opening = .asItIs
    ) -> Result<OpenJournal, JournalProblem> {
        if lock == nil {
            do {
                lock = try JournalLock.take(in: folder)
            } catch .heldElsewhere {
                return .failure(.openElsewhere)
            } catch {
                let unavailability = Journal.whyUnavailable(in: folder)
                return .failure(
                    .notOpened(unavailability.map { .unavailable($0) } ?? .couldNotOpen))
            }
        }
        let journal: Journal
        do {
            journal = try Self.journal(in: Self.journalFolder(in: folder), by: opening)
        } catch {
            return .failure(.notOpened(error))
        }
        let library = OpenLibrary.current()
        // What failed in the journal before is never done in this one.
        library.problems.journalOpened()
        afterClose = nil
        generation += 1
        let opening = generation
        journal.onClose = { [weak self] in self?.journalClosed(opening) }
        takeRows.opened(journal)
        let opened = OpenJournal(
            journal, on: library, takeRows: takeRows, preferences: preferences)
        for part in appWideParts {
            (part as? JournalBound)?.bind(to: journal, problems: library.problems)
            opened.people.join(part)
        }
        tidy(journal, problems: library.problems)
        #if DEBUG
            UITestJournal.setUp(opened, on: library)
            JournalRulesCheck.run(on: journal)
        #endif
        notice = notices.due(
            journalFolder: Self.journalFolder(in: folder), library: library.location.folder)
        return .success(opened)
    }

    /// Lets the preferences and the parts bound to the journal go of it.
    private func unbindParts() {
        preferences.unbind()
        for part in appWideParts { (part as? JournalBound)?.unbind() }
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

    /// The journal kept in `folder`, opened by `opening`.
    private static func journal(
        in folder: URL, by opening: Opening
    ) throws(Journal.OpenFailure) -> Journal {
        switch opening {
        case .asItIs: try Journal(storage: .folder(folder), beforeSaving: beforeSaving)
        case .startingNew: try Journal.startingNew(in: folder, beforeSaving: beforeSaving)
        }
    }

    /// The journal's folder, in the app's own `folder`.
    private static func journalFolder(in folder: URL) -> URL {
        folder.appending(path: "Journal", directoryHint: .isDirectory)
    }

    /// The app's own folder: in Application Support, named for this
    /// build's bundle identifier, so Release and Debug keep theirs apart.
    /// A UI test's launch keeps its own, in its library's folder, which the
    /// test's sweep removes. Nil without a bundle identifier.
    private static func appFolder() -> URL? {
        #if DEBUG
            if let appFolder = UITestJournal.appFolder { return appFolder }
        #endif
        guard let identifier = Bundle.main.bundleIdentifier else { return nil }
        return URL.applicationSupportDirectory.appending(
            path: identifier, directoryHint: .isDirectory)
    }
}
