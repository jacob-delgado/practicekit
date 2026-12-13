import XCTest

/// The test case every UI test suite is: as a test ends, a picture of the
/// window if it failed.
///
/// XCTest's automatic screenshots are off (project.yml): one before and
/// after every click and key cost three quarters of a second a test. The
/// window alone, never the whole screen, which shows whatever else is open.
class UITestCase: XCTestCase {
    @MainActor
    override func tearDown() async throws {
        if let testRun, testRun.totalFailureCount > 0 { attachWindow() }
        try await super.tearDown()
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
