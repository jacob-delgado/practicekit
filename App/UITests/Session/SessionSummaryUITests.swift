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
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }

        // Act
        app.finishSession()

        // Assert: of what, how many, at what tempo, and what passes
        XCTAssertTrue(
            app.sheets.staticTexts["Song 120: 3 at full speed (120 BPM); 5 in a row passes"]
                .waitForExistence(timeout: 10))
    }

    @MainActor
    func testEscapeClosesTheSummaryAsDoneDoes() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("5 min", song: "Song A")
        app.finishSession()

        // Act
        app.typeKey(.escape, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.sheets.buttons["Done"].waitForNonExistence(timeout: 5))
    }
}
