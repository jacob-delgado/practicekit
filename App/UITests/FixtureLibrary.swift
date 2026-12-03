import XCTest

/// Names the songs the app should synthesize for a UI test (the app builds
/// them itself; see `UITestLibrary` in the app target for why).
struct FixtureLibrary {
    let songs: [String]
    var songsWithoutStems: [String] = []
    /// Songs the app writes and queues for import at launch.
    var imports: [String] = []
    /// Whether the app opens on the tuner, as it does for people; most tests
    /// start past it.
    var opensOnTuner = false

    /// Launches the app with this library instead of ~/Music/PracticeKit.
    @MainActor
    func launch(_ app: XCUIApplication = XCUIApplication()) -> XCUIApplication {
        // Never restore windows saved by an earlier test's launch: the harness
        // kills the app, and macOS may then restore it with no window at all.
        app.launchArguments += ["-ApplePersistenceIgnoreState", "YES"]
        app.launchArguments += ["-opensOnTuner", opensOnTuner ? "YES" : "NO"]
        // Lay windows out for CI's 1024 by 768 screen on any display, so a
        // layout that overflows there fails here too.
        app.launchEnvironment["PRACTICEKIT_UI_TEST_SCREEN"] = "1024x743"
        app.launchEnvironment["PRACTICEKIT_UI_TEST_LIBRARY"] =
            songs.joined(separator: ";") + "|" + songsWithoutStems.joined(separator: ";")
        if !imports.isEmpty {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_IMPORT"] = imports.joined(separator: ";")
        }
        app.launch()
        return app
    }
}
