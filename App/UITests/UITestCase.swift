import CoreGraphics
import UniformTypeIdentifiers
import XCTest
import notify

/// The test case every UI test suite is: a test stops at its first
/// failure, and as it ends, a picture of each of the app's windows if it
/// failed, then the app quits.
///
/// XCTest's automatic screenshots are off (the UI test plan): one before and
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
        Self.connectToWindowServer()
    }

    /// Synchronous: after a failed test, an `async` tearDown has the test
    /// runner exit (code 75) and a new one go on from the next test, so
    /// CI's retry of the failed test never runs. XCTest calls this on the
    /// main thread, where the app is pictured and quit; the test case
    /// isn't the main actor's, so what that hands back is reported here.
    /// The pictures are attached before the app is quit, so a quit that
    /// fails can't lose them.
    override func tearDown() {
        if (testRun?.totalFailureCount ?? 0) > 0 {
            MainActor.assumeIsolated { UITestCase.pictures() }.forEach(attach)
        }
        if let warning = MainActor.assumeIsolated({ UITestCase.quitApp() }) {
            record(
                XCTIssue(type: .assertionFailure, compactDescription: warning, severity: .warning))
        }
        super.tearDown()
    }

    /// Connects the test runner to the window server, which XCTest leaves
    /// to the runner's first look at the screen. A fresh runner aborted,
    /// printing "Assertion failed: (did_initialize), function
    /// CGS_REQUIRE_INIT", when that look was a picture (an audit's, or a
    /// failed test's, before any click), in SkyLight's
    /// SLSGetActiveDisplayList, or a key typed to the app, in
    /// SLGetDisplaysWithRect. Asking for the main display connects it.
    /// Run alone, LaunchTunerUITests' testEscapeSkipsTheLaunchTuner crashed
    /// without it (as did a test since removed, of a journal that couldn't
    /// open), so a later Xcode can be checked for whether it is still
    /// needed.
    private static func connectToWindowServer() {
        _ = CGMainDisplayID()
    }

    private struct Picture: Sendable {
        let name: String
        let png: Data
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
    private static func quitApp() -> String? {
        let app = XCUIApplication()
        guard app.state != .notRunning else { return nil }
        let status = notify_post(UITestQuitSignal.name(token: UITestQuitSignal.runToken))
        let quit = status == NOTIFY_STATUS_OK && app.wait(for: .notRunning, timeout: 10)
        guard !quit else { return nil }
        app.terminate()
        return "The app didn't quit itself as the test ended (notify status \(status)), so "
            + "the test ended it: was it launched through FixtureLibrary?"
    }

    /// Pictures each of the app's windows as the test failed, whichever it
    /// failed in; on CI, the screen when the app has none.
    @MainActor
    private static func pictures() -> [Picture] {
        let app = XCUIApplication()
        let windows = app.state == .notRunning ? [] : app.windows.allElementsBoundByIndex
        var pictures = windows.filter(\.exists).map { window in
            Picture(
                name: "The window as the test failed: \(window.title)",
                png: window.screenshot().pngRepresentation)
        }
        if windows.isEmpty, runsOnCI {
            pictures.append(
                Picture(
                    name: "The screen as the test failed, with no window",
                    png: XCUIScreen.main.screenshot().pngRepresentation))
        }
        return pictures
    }

    private func attach(_ picture: Picture) {
        let attachment = XCTAttachment(
            data: picture.png, uniformTypeIdentifier: UTType.png.identifier)
        attachment.name = picture.name
        attachment.lifetime = .keepAlways
        add(attachment)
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
