#if DEBUG
    import AppKit
    import notify

    /// Under UI test, the app quits itself as a test ends: the runner posts
    /// ``name`` from its tearDown. XCTest otherwise ends the app as the next
    /// test launches it, which takes two seconds a test, where quitting
    /// takes a tenth of one.
    enum UITestQuit {
        /// The Darwin notification the runner posts; the runner's sandbox
        /// lets it post one, and nothing else reaches the app as cheaply.
        static let name = "io.github.jacob-delgado.practicekit.ui-test.quit"

        /// Quits on ``name``, from now on.
        static func listen() {
            var token: Int32 = 0
            notify_register_dispatch(name, &token, .main) { _ in
                MainActor.assumeIsolated { quit() }
            }
        }

        /// Saves what quitting saves, as everything that keeps work does on
        /// `willTerminateNotification`, then exits without asking, as a
        /// test's end can come with a sheet or a session up.
        @MainActor
        private static func quit() {
            NotificationCenter.default.post(
                name: NSApplication.willTerminateNotification, object: NSApp)
            exit(0)
        }
    }
#endif
