import XCTest

/// The appearance and accent color a run of UI tests asks the app for,
/// whatever this Mac's own are, so Light Mode and the accents a person
/// may choose are measured too: this Mac runs in Dark Mode, and CI's 1x
/// screen measures no contrast (App/CLAUDE.md, *UI tests*). Set for a
/// run (`PRACTICEKIT_UI_APPEARANCE=light just test-ui-only TrashUITests`),
/// they reach the tests as `TEST_RUNNER_…` variables, and the app as
/// launch arguments: the appearance as everyone's preference, and the
/// accent in the app's argument domain, which outranks the Mac's own
/// settings for that launch alone and changes none of them. Unset, the
/// app takes the Mac's.
enum UITestLook {
    /// The launch arguments for the appearance and accent asked for, if
    /// any; a value it doesn't know fails the test, naming the ones it
    /// does.
    static var launchArguments: [String] {
        appearanceArguments + accentArguments
    }

    /// The app's own appearance, everyone's preference under UI test
    /// (`UITestPreferences`), as a person sets it in Settings › General.
    private static var appearanceArguments: [String] {
        switch asked("PRACTICEKIT_UI_APPEARANCE") {
        case nil: return []
        case let appearance? where ["light", "dark"].contains(appearance):
            return ["-appearance", appearance]
        case let other?:
            XCTFail("PRACTICEKIT_UI_APPEARANCE is \(other): light or dark")
            return []
        }
    }

    /// `AppleAccentColor`, the accent System Settings › Appearance
    /// chooses, by its number there: graphite -1, yellow 2.
    private static var accentArguments: [String] {
        switch asked("PRACTICEKIT_UI_ACCENT") {
        case nil: return []
        // Quoted, as a property list's string: a bare "-1" reads as
        // another argument's name, and the accent stays the Mac's.
        case "graphite": return ["-AppleAccentColor", "\"-1\""]
        case "yellow": return ["-AppleAccentColor", "2"]
        case let other?:
            XCTFail("PRACTICEKIT_UI_ACCENT is \(other): graphite or yellow")
            return []
        }
    }

    /// The value `variable` was set to for the run, if any: xcodebuild
    /// passes a variable to the tests without its `TEST_RUNNER_` prefix.
    private static func asked(_ variable: String) -> String? {
        ProcessInfo.processInfo.environment[variable].flatMap { $0.isEmpty ? nil : $0 }
    }
}
