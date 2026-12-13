import XCTest
import notify

/// The test case every UI test suite is: a test stops at its first
/// failure, and as it ends, a picture of each of the app's windows if it
/// failed, then the app quits.
///
/// XCTest's automatic screenshots are off (project.yml): one before and
/// after every click and key cost three quarters of a second a test. A
/// failed test's result bundle holds a picture of each window instead,
/// named "The window as the test failed: " and the window's title. The
/// windows alone, never the whole screen, which on a person's Mac shows
/// whatever else is open: only on CI, whose screen is the runner's, and
/// only when the app has no window left to picture (it crashed, or never
/// showed one), "The screen as the test failed, with no window".
class UITestCase: XCTestCase {
    /// A test stops at its first failure: the steps after it fail for its
    /// sake, and the picture taken as the test ends shows where it stood.
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    @MainActor
    override func tearDown() async throws {
        if let testRun, testRun.totalFailureCount > 0 { attachPictures() }
        quitApp()
        try await super.tearDown()
    }

    /// Has the app quit itself (`UITestQuit`, in the app's Debug build),
    /// and waits until it has: XCTest otherwise ends it as the next test
    /// launches, which took two seconds a test where quitting takes a
    /// twentieth of one. XCTest's own wait on the app's state, which hears
    /// of the quit sooner than looking would. Up to ten seconds, as long as
    /// a take being saved holds the quit up; then it ends the app and
    /// warns, without failing the test, so a hook that stopped working
    /// costs a warning a test, not an hour unseen.
    @MainActor
    private func quitApp() {
        let app = XCUIApplication()
        guard app.state != .notRunning else { return }
        let status = notify_post(UITestQuitSignal.name(token: UITestQuitSignal.runToken))
        let quit = status == NOTIFY_STATUS_OK && app.wait(for: .notRunning, timeout: 10)
        guard !quit else { return }
        record(
            XCTIssue(
                type: .assertionFailure,
                compactDescription:
                    "The app didn't quit itself as the test ended (notify status \(status)), so "
                    + "the test ended it: was it launched through FixtureLibrary?",
                severity: .warning))
        app.terminate()
    }

    /// Pictures each of the app's windows as the test failed, whichever it
    /// failed in; on CI, the screen when the app has none.
    @MainActor
    private func attachPictures() {
        let app = XCUIApplication()
        let windows = app.state == .notRunning ? [] : app.windows.allElementsBoundByIndex
        for window in windows where window.exists {
            attach(window.screenshot(), named: "The window as the test failed: \(window.title)")
        }
        if windows.isEmpty, Self.runsOnCI {
            attach(
                XCUIScreen.main.screenshot(), named: "The screen as the test failed, with no window"
            )
        }
    }

    @MainActor
    private func attach(_ screenshot: XCUIScreenshot, named name: String) {
        let picture = XCTAttachment(screenshot: screenshot)
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    /// Whether the tests run on CI, which `just test-ui-shard` passes on
    /// to the runner as `TEST_RUNNER_CI`.
    private static var runsOnCI: Bool {
        !(ProcessInfo.processInfo.environment["CI"] ?? "").isEmpty
    }
}

extension UITestQuitSignal {
    /// This run's token, the same for every app it launches.
    static let runToken = UUID().uuidString
}
