import XCTest
import notify

/// The test case every UI test suite is: a test stops at its first
/// failure, and as it ends, a picture of the window if it failed, then the
/// app quits.
///
/// XCTest's automatic screenshots are off (project.yml): one before and
/// after every click and key cost three quarters of a second a test. The
/// window alone, never the whole screen, which shows whatever else is open.
class UITestCase: XCTestCase {
    /// A test stops at its first failure: the steps after it fail for its
    /// sake, and the picture taken as the test ends shows where it stood.
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    @MainActor
    override func tearDown() async throws {
        if let testRun, testRun.totalFailureCount > 0 { attachWindow() }
        quitApp()
        try await super.tearDown()
    }

    /// Has the app quit itself (`UITestQuit`, in the app's Debug build),
    /// and waits until it has: XCTest otherwise ends it as the next test
    /// launches, which took two seconds a test where quitting takes a tenth
    /// of one.
    @MainActor
    private func quitApp() {
        let app = XCUIApplication()
        guard app.state != .notRunning else { return }
        notify_post("io.github.jacob-delgado.practicekit.ui-test.quit")
        _ = eventually(within: 5, for: "the app to quit") { app.state == .notRunning }
    }

    @MainActor
    private func attachWindow() {
        let window = XCUIApplication().windows.firstMatch
        guard window.exists else { return }
        let picture = XCTAttachment(screenshot: window.screenshot())
        picture.name = "The window as the test failed"
        picture.lifetime = .keepAlways
        add(picture)
    }
}
