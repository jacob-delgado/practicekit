import XCTest

/// Today's "This week": full, short and rest days told apart.
final class WeekUITests: XCTestCase {
    @MainActor
    func testAQuickSessionMakesTodayAShortPracticeDay() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        let weekday = Date.now.formatted(.dateTime.weekday(.wide))
        let notYet = app.staticTexts["\(weekday): not yet"]
        XCTAssertTrue(notYet.exists, "today starts as not yet practiced")

        // Act: a session of a few seconds
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Assert: under ten minutes, so a short day
        XCTAssertTrue(
            app.staticTexts["\(weekday): a short practice day"].waitForExistence(timeout: 10))
    }
}
