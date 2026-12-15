#if DEBUG
    import AppKit
    import notify

    /// Under UI test, the app quits itself as a test ends: the runner posts
    /// ``UITestQuitSignal`` from its tearDown, a Darwin notification, which
    /// its sandbox lets it post and which reaches the app at once. XCTest
    /// otherwise ends the app as the next test launches it, which takes two
    /// seconds a test, where quitting takes a tenth of one.
    enum UITestQuit {
        /// Quits on the signal of the run that launched the app, from now
        /// on; not at all for an app launched without one.
        static func listen() {
            guard let token = ProcessInfo.processInfo.environment[UITestQuitSignal.variable] else {
                return
            }
            var registration: Int32 = 0
            let status = notify_register_dispatch(
                UITestQuitSignal.name(token: token), &registration, .main
            ) { _ in
                MainActor.assumeIsolated { quit() }
            }
            if status != NOTIFY_STATUS_OK {
                // The test then ends the app itself, and says so.
                NSLog("UI test: can't listen for the test's quit (notify status %u)", status)
            }
        }

        /// Saves what quitting saves (``QuitSaves``), then exits without
        /// asking, as a test's end can come with a sheet or a session up:
        /// not `NSApp.terminate`, which a sheet or a modal holds up. Every
        /// observer of `willTerminateNotification` sees one, posted by
        /// hand.
        @MainActor
        private static func quit() {
            Task {
                QuitSaves.shared.saveWhatWaits()
                QuitSaves.shared.endWhatQuittingEnds()
                _ = await QuitSaves.shared.takesStillSaving()
                NotificationCenter.default.post(
                    name: NSApplication.willTerminateNotification, object: NSApp)
                exit(0)
            }
        }
    }
#endif
