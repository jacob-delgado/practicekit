#if DEBUG
    import Foundation

    extension UserDefaults {
        /// Settings for UI tests, emptied at every launch but a test's
        /// relaunch, which keeps them as a person's does: each test starts
        /// from the defaults, whatever the last one changed, and none of
        /// it reaches the Debug app `just run` opens. A launch argument
        /// (`-opensOnTuner NO`) still sets a value for the test, as it
        /// does in the app's own.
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
