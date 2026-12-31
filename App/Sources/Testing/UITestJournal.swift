#if DEBUG
    import Foundation
    @_spi(DerivedFactsTesting) import Journal
    import Library

    /// The journal under UI test: where it is kept, what a test asks for
    /// as it opens, and how it starts when a test asks
    /// (`PRACTICEKIT_UI_TEST_JOURNAL`): one that can't open (`unopenable`),
    /// a save that fails (`save-fails`), a Trash note refused
    /// (`trash-note-refused`), a song's status refused
    /// (`status-refused`), a song's new title refused
    /// (`rename-refused`), a reply taken in whose read fails once
    /// (`reply-read-fails`), refused (`reply-refused`) or whose save
    /// closes the journal (`reply-closes-the-journal`), one of an
    /// earlier version (`earlier-version`), one the library keeps
    /// (`kept-in-library`), or a practice history an earlier build kept
    /// (`practice-history-out-of-date`), with a read that fails once
    /// while it updates (`practice-history-out-of-date-read-fails`).
    @MainActor
    enum UITestJournal {
        /// The app's own folder for this launch, where its journal is
        /// kept: in its library's folder, which the test's sweep removes,
        /// and which a relaunch keeps. Nil when not under UI test.
        nonisolated static var appFolder: URL? { UITestLibrary.folder.map(appFolder(in:)) }

        /// Makes the journal of the launch's `library` as the test asks:
        /// one that can't open, a file where its folder goes; one of an
        /// earlier version, its version file alone; or one the library
        /// keeps, an empty store where builds before kept it.
        nonisolated static func prepareIfAsked(
            inLibrary library: URL, environment: [String: String]
        ) {
            let app = appFolder(in: library)
            switch environment["PRACTICEKIT_UI_TEST_JOURNAL"] {
            case "unopenable":
                try? FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
                try? Data().write(to: app.appending(path: "Journal"))
            case "earlier-version":
                let journal = app.appending(path: "Journal", directoryHint: .isDirectory)
                try? FileManager.default.createDirectory(
                    at: journal, withIntermediateDirectories: true)
                try? Data("version 0\nshape 0\n".utf8).write(
                    to: journal.appending(path: "journal.version"))
            case "kept-in-library":
                let earlier = library.appending(path: ".practicekit", directoryHint: .isDirectory)
                try? FileManager.default.createDirectory(
                    at: earlier, withIntermediateDirectories: true)
                try? Data().write(to: earlier.appending(path: "journal.store"))
            default: return
            }
        }

        nonisolated private static func appFolder(in library: URL) -> URL {
            library.appending(path: ".application-support", directoryHint: .isDirectory)
        }

        /// Whether the test asks for the launch's first save to fail.
        private static let saveFails =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_JOURNAL"] == "save-fails"
        private static var hasFailed = false

        /// Throws before the launch's first save, or a reply's, when the
        /// test asks: the journal closes, as after a full disk, and opens
        /// again on Try Again, whose saves go through.
        static func failSaveIfAsked() throws {
            if nextSaveFails {
                nextSaveFails = false
                throw CocoaError(.fileWriteOutOfSpace)
            }
            guard saveFails, !hasFailed else { return }
            hasFailed = true
            throw CocoaError(.fileWriteOutOfSpace)
        }

        /// Whether the test asks for the first note of a song moved to the
        /// Trash to be refused.
        private static let trashNoteRefused =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_JOURNAL"]
            == "trash-note-refused"
        private static var hasRefusedTrashNote = false

        /// Throws before the first note of a song moved to the Trash, when
        /// the test asks, as the store refuses a save as invalid: the
        /// journal carries on, and the next note goes through.
        static func refuseTrashNoteIfAsked() throws {
            guard trashNoteRefused, !hasRefusedTrashNote else { return }
            hasRefusedTrashNote = true
            throw Journal.Failure.notSaved
        }

        /// Whether the test asks for the first status set of a song to be
        /// refused.
        private static let statusRefused =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_JOURNAL"]
            == "status-refused"
        private static var hasRefusedStatus = false

        /// Throws before the first status set of a song, when the test
        /// asks, as the store refuses a save as invalid: the journal
        /// carries on, and the next status goes through.
        static func refuseStatusIfAsked() throws {
            guard statusRefused, !hasRefusedStatus else { return }
            hasRefusedStatus = true
            throw Journal.Failure.notSaved
        }

        /// Whether the test asks for the first new title of a song to be
        /// refused.
        private static let renameRefused =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_JOURNAL"]
            == "rename-refused"
        private static var hasRefusedRename = false

        /// Throws before the first new title of a song is saved, when the
        /// test asks, as the store refuses a save as invalid: the journal
        /// carries on, and the next title goes through.
        static func refuseRenameIfAsked() throws {
            guard renameRefused, !hasRefusedRename else { return }
            hasRefusedRename = true
            throw Journal.Failure.notSaved
        }

        /// Whether the test asks for the first Undo of I Know This One to
        /// be refused.
        private static let scaleUndoRefused =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_JOURNAL"]
            == "scale-undo-refused"
        private static var hasRefusedScaleUndo = false

        /// Throws before the first Undo of I Know This One is saved, when
        /// the test asks, as the store refuses a save as invalid: the step
        /// says so, and the next Undo goes through.
        static func refuseScaleUndoIfAsked() throws {
            guard scaleUndoRefused, !hasRefusedScaleUndo else { return }
            hasRefusedScaleUndo = true
            throw Journal.Failure.notSaved
        }

        /// How the test asks a reply taken in to fail, if it does:
        /// `reply-read-fails`, `reply-refused` or
        /// `reply-closes-the-journal`.
        private static let replyFails = ProcessInfo.processInfo.environment[
            "PRACTICEKIT_UI_TEST_JOURNAL"]
        private static var hasFailedReply = false
        /// Whether the journal's next save fails, as the test asked of a
        /// reply's.
        private static var nextSaveFails = false

        /// Fails a reply as it is taken in, as the test asks: the first's
        /// read of the practice history fails, and Try Again's goes
        /// through; every one is refused as invalid, as the store would
        /// refuse it again, the journal carrying on; or the first's save
        /// fails, as on a full disk, and the journal closes.
        static func failReplyIfAsked() throws {
            switch replyFails {
            case "reply-read-fails" where !hasFailedReply:
                hasFailedReply = true
                throw CocoaError(.fileReadUnknown)
            case "reply-refused": throw Journal.Failure.notSaved
            case "reply-closes-the-journal" where !hasFailedReply:
                hasFailedReply = true
                nextSaveFails = true
            default: return
            }
        }

        /// Whether the test asks for the practice history of whoever
        /// practices to be out of date at launch, as an earlier build's
        /// would be.
        private static let practiceHistoryOutOfDate =
            practiceHistoryUpdatesFail || readFailsWhilePracticeHistoryUpdates
        /// Whether the test asks for the practice history's first two
        /// updates to fail.
        private static let practiceHistoryUpdatesFail =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_JOURNAL"]
            == "practice-history-out-of-date"
        /// Whether the test asks for a read to fail once at launch, while
        /// the practice history updates, so Try Again's work reads every
        /// page again during the update.
        private static let readFailsWhilePracticeHistoryUpdates =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_JOURNAL"]
            == "practice-history-out-of-date-read-fails"
        private static var hasFailedRead = false
        /// How many of the practice history's updates failed, as the test
        /// asks: the first two.
        private static var practiceHistoryUpdatesFailed = 0
        /// Whether the test let the practice history's update go on, from
        /// the File menu under UI test.
        static var practiceHistoryUpdateGoesOn = false

        /// Makes the practice history of whoever practices in `opened` out
        /// of date, when the test asks, and updates it, as choosing them
        /// would.
        static func outdatePracticeHistoryIfAsked(in opened: OpenJournal) throws {
            guard practiceHistoryOutOfDate, let person = opened.people.current else { return }
            try opened.journal.forgetDerivedFactsFingerprint(of: person)
            opened.practiceHistory.update()
        }

        /// Throws at the launch's read the test asks to fail once, while
        /// the practice history updates; Try Again's read goes through.
        static func failReadIfAsked() throws {
            guard readFailsWhilePracticeHistoryUpdates, !hasFailedRead else { return }
            hasFailedRead = true
            throw CocoaError(.fileReadUnknown)
        }

        /// Whether the test asks the Journal's month read to take a while
        /// (`PRACTICEKIT_UI_TEST_JOURNAL_READS=slow`).
        private static let monthReadsSlowly =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_JOURNAL_READS"] == "slow"

        /// What the Journal's month read runs between its parts: under a
        /// test that asks for slow reads, a second, so keys typed land
        /// while a read is under way; otherwise anything else the main
        /// actor has to do.
        static func betweenMonthReadParts() async {
            guard monthReadsSlowly else {
                await Task.yield()
                return
            }
            // Cancelled, a newer read took over, and this one stops at its
            // next check.
            try? await Task.sleep(for: .seconds(1))
        }

        /// What the practice history's update runs between its writes:
        /// under a test that asks for it out of date, the first two
        /// updates fail, at launch and at the first Try Again, unless the
        /// test asks for a read to fail instead, and the next waits at each
        /// turn until the test lets it go on, so each state stays while the
        /// test reads it; otherwise anything else the main actor has to do.
        static func betweenPracticeHistoryWrites() async throws {
            guard practiceHistoryOutOfDate else {
                await Task.yield()
                return
            }
            guard !practiceHistoryUpdatesFail || practiceHistoryUpdatesFailed >= 2 else {
                practiceHistoryUpdatesFailed += 1
                throw CocoaError(.fileReadUnknown)
            }
            // Looked at ten times a second, for the test's menu click.
            while !practiceHistoryUpdateGoesOn { try await Task.sleep(for: .milliseconds(100)) }
        }

        /// Writes what the test asks for into `opened`'s journal, on
        /// `library`: its songs, passed scales, yesterday's practice, a
        /// reviewer's suggestion, people, how the person practicing set
        /// the songs up, a practice history out of date, a read that fails
        /// once, and takes that can't be played.
        static func setUp(_ opened: OpenJournal, on library: OpenLibrary) {
            let journal = opened.journal
            library.problems.attempt(.notSaved("the test's songs")) {
                try UITestLibrary.know(in: journal)
            }
            library.problems.attempt(.notSaved("the test's passed scales")) {
                try UITestScales.passIfAsked(in: journal, on: .now)
            }
            library.problems.attempt(.notSaved("the test's practice yesterday")) {
                try UITestHistory.practiceIfAsked(in: journal, on: .now)
            }
            library.problems.attempt(.notSaved("the test's reply")) {
                try UITestReply.suggestIfAsked(in: journal)
            }
            UITestPeople.addIfAsked(to: opened.people)
            library.problems.attempt(.notSaved("the test's song setups")) {
                try UITestLibrary.keepSetups(in: journal, for: opened.people.current)
            }
            library.problems.attempt(.notSaved("the test's practice history out of date")) {
                try outdatePracticeHistoryIfAsked(in: opened)
            }
            library.problems.attempt(.notRead("the test's read")) { try failReadIfAsked() }
            library.problems.attempt(.notSaved("the test's takes that can't be played")) {
                try UITestLibrary.keepUnplayableTakes(in: journal, for: opened.people.current)
            }
        }
    }
#endif
