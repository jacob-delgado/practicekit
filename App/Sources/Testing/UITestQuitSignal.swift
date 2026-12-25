#if DEBUG
    /// The Darwin notification by which a UI test has the app it launched
    /// quit itself, in the app and the UI tests alike: the project builds
    /// this file into both. A Darwin notification reaches every process on
    /// the Mac, so its name carries a token each run of the UI tests makes,
    /// and an app quits only on its own run's, never another worktree's or
    /// Xcode's.
    enum UITestQuitSignal {
        /// The launch environment's variable that gives the app its run's
        /// token; an app launched without it doesn't listen.
        static let variable = "PRACTICEKIT_UI_TEST_QUIT"

        /// The notification's name for the run whose token is `token`.
        static func name(token: String) -> String {
            "io.github.jacob-delgado.practicekit.ui-test.quit.\(token)"
        }

        /// Why the quit event a test has the app send itself says it
        /// quits: Log Out, as asked, or Restart, Shut Down or a logout
        /// already confirmed, which loginwindow sends.
        enum Reason: String, CaseIterable {
            case logOut
            case reallyLogOut
        }

        /// The notification's name by which the run whose token is
        /// `token` has the app send itself the quit event, for `reason`,
        /// as loginwindow sends it: Log Out and Restart are never tried
        /// for real, as they would end the person's session.
        static func eventName(token: String, reason: Reason) -> String {
            "io.github.jacob-delgado.practicekit.ui-test.quit-event.\(reason.rawValue).\(token)"
        }
    }
#endif
