import XCTest

/// Names the songs the app should synthesize for a UI test (the app builds
/// them itself; see `UITestLibrary` in the app target for why).
struct FixtureLibrary {
    let songs: [String]
    var songsWithoutStems: [String] = []

    /// Launches the app with this library instead of ~/Music/PracticeKit.
    @MainActor
    func launch() -> XCUIApplication {
        let app = XCUIApplication()
        // Never restore windows saved by an earlier test's launch: the harness
        // kills the app, and macOS may then restore it with no window at all.
        app.launchArguments += ["-ApplePersistenceIgnoreState", "YES"]
        app.launchEnvironment["PRACTICEKIT_UI_TEST_LIBRARY"] =
            songs.joined(separator: ";") + "|" + songsWithoutStems.joined(separator: ";")
        app.launch()
        return app
    }
}
