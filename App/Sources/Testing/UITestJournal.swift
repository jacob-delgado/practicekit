#if DEBUG
    import Foundation
    import Journal
    import Library

    /// The journal under UI test: where it is kept, what a test asks for
    /// as it opens, and how it starts when a test asks
    /// (`PRACTICEKIT_UI_TEST_JOURNAL`): one that can't open (`unopenable`),
    /// a save that fails (`save-fails`), a Trash note refused
    /// (`trash-note-refused`), a song's status refused
    /// (`status-refused`), a song's new title refused
    /// (`rename-refused`), one of an earlier version
    /// (`earlier-version`), or one the library keeps (`kept-in-library`).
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

        /// Throws before the launch's first save, when the test asks: the
        /// journal closes, as after a full disk, and opens again on Try
        /// Again, whose saves go through.
        static func failSaveIfAsked() throws {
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

        /// Writes what the test asks for into `opened`'s journal, on
        /// `library`: its songs, passed scales, yesterday's practice, a
        /// reviewer's suggestion, people, and takes that can't be played.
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
            UITestLibrary.writeUnplayableTakes(recordedBy: opened.people.current?.id)
        }
    }
#endif
