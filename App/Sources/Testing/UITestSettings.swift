#if DEBUG
    import Foundation

    extension UserDefaults {
        /// Settings for UI tests, apart from the person's: the tests drive
        /// the real app, which shares its settings with the person's own
        /// copy, so what a test changes is kept here instead, emptied at
        /// every launch but a test's relaunch, which keeps them as a
        /// person's does. A launch argument (`-opensOnTuner NO`) still
        /// sets a value for the test, as it does in the app's own.
        @MainActor static let uiTests: UserDefaults = {
            let name = "PracticeKit.UITests"
            guard let defaults = UserDefaults(suiteName: name) else {
                preconditionFailure(
                    "A suite is refused only when named for the app or the global domain; \(name) is neither."
                )
            }
            if !UITestLibrary.isRelaunch { defaults.removePersistentDomain(forName: name) }
            return defaults
        }()
    }
#endif
