#if DEBUG
    import Foundation
    import Journal
    import Library

    /// The journal under UI test: what a test asks for as it opens, and a
    /// save that fails when a test asks for one
    /// (`PRACTICEKIT_UI_TEST_JOURNAL=save-fails`), as a full disk would.
    @MainActor
    enum UITestJournal {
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

        /// Writes what the test asks for into `opened`'s journal, on
        /// `library`: passed scales, yesterday's practice, people, and takes
        /// that can't be played.
        static func setUp(_ opened: OpenJournal, on library: OpenLibrary) {
            let journal = opened.journal
            library.problems.attempt(.notSaved("the test's passed scales")) {
                try UITestScales.passIfAsked(in: journal, on: .now)
            }
            library.problems.attempt(.notSaved("the test's practice yesterday")) {
                try UITestHistory.practiceIfAsked(in: journal, on: .now)
            }
            UITestPeople.addIfAsked(to: opened.people)
            UITestLibrary.writeUnplayableTakes(recordedBy: opened.people.current?.id)
        }
    }
#endif
