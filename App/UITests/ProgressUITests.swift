import XCTest

final class ProgressUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testProgressSaysWhenThereIsNotEnoughYetAndPassesTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: a new journal has no verdicts and draws no empty charts
        XCTAssertTrue(app.staticTexts["Are you getting better?"].waitForExistence(timeout: 5))
        // Each verdict reads as its measure, then the verdict.
        let verdict = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Not enough yet'"))
        XCTAssertTrue(verdict.firstMatch.exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testAFinishedSessionCountsInTheTotals() throws {
        // Arrange: one short session
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Finish"].waitForExistence(timeout: 10))
        app.buttons["Finish"].click()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert
        // A total reads as its name, then the number.
        let sessions = app.staticTexts.matching(
            NSPredicate(format: "label == 'Sessions' AND value == '1'"))
        XCTAssertTrue(sessions.firstMatch.waitForExistence(timeout: 5))
    }
}
