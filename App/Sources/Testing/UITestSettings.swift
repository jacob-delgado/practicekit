#if DEBUG
    import Foundation
    import Journal

    extension UserDefaults {
        /// Settings for UI tests, emptied at every launch but a test's
        /// relaunch, which keeps them as a person's does: each test starts
        /// from the defaults, whatever the last one changed, and none of
        /// it reaches the Debug app `just run` opens. A launch argument
        /// still sets a value for the test, as it does in the app's own;
        /// one for a person's preference, ``UITestPreferences``.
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

    /// A UI test's launch arguments for a preference (`-opensOnTuner NO`,
    /// `-plansBreaks NO`, `-appearance light`), read over whatever each
    /// person kept, for everyone, as a launch argument is read over the
    /// app's settings.
    enum UITestPreferences {
        /// Sets each preference a launch argument names in `preferences`.
        @MainActor static func launchArguments(_ preferences: inout Person.Preferences) {
            take(\.opensOnTuner, named: "opensOnTuner", into: &preferences)
            take(\.plansBreaks, named: "plansBreaks", into: &preferences)
            if let appearance = UserDefaults.uiTests.string(forKey: "appearance")
                .flatMap(Person.Preferences.Appearance.init(rawValue:))
            {
                preferences.appearance = appearance
            }
        }

        /// Sets `field` to the launch argument `name`'s YES or NO, where
        /// there is one. A UI test's settings start empty, and nothing
        /// keeps a preference in them, so only a launch argument answers.
        @MainActor private static func take(
            _ field: WritableKeyPath<Person.Preferences, Bool>, named name: String,
            into preferences: inout Person.Preferences
        ) {
            guard UserDefaults.uiTests.object(forKey: name) != nil else { return }
            preferences[keyPath: field] = UserDefaults.uiTests.bool(forKey: name)
        }
    }
#endif
