import XCTest

/// The Session Saved summary: what the session did, in words a teacher
/// reads.
final class SessionSummaryUITests: XCTestCase {
    @MainActor
    func testTheSummarySaysTheTempoTheMostCleanInARowHeld() throws {
        // Arrange: a session on Song 120 at full speed: the cold run, then
        // three clean
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }

        // Act
        app.finishSession()

        // Assert: how many, how far from passing, and at what tempo
        XCTAssertTrue(app.sheets.staticTexts["3 of 5, at 120 BPM"].waitForExistence(timeout: 10))
    }
}
