#if DEBUG
    import Foundation

    /// The marking of a loop's runs as the section it was saved as, under
    /// UI test: when the test asks (`PRACTICEKIT_UI_TEST_LOOP_MARKING=fails`),
    /// the launch's first marking fails before it writes, as on a full
    /// disk, and the next goes through.
    @MainActor
    enum UITestLoopMarking {
        static let variable = "PRACTICEKIT_UI_TEST_LOOP_MARKING"

        private static let fails = ProcessInfo.processInfo.environment[variable] == "fails"
        private static var hasFailed = false

        /// Throws the first time, when the test asks.
        static func failIfAsked() throws {
            guard fails, !hasFailed else { return }
            hasFailed = true
            throw CocoaError(.fileWriteOutOfSpace)
        }
    }
#endif
