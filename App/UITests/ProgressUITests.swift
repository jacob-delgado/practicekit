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
        XCTAssertTrue(app.staticTexts["Not enough yet"].firstMatch.exists)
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
        let sessions = app.descendants(matching: .any)
            .matching(
                NSPredicate(
                    format: "label BEGINSWITH '1, Sessions' OR label BEGINSWITH '1 Sessions'"))
        XCTAssertTrue(sessions.firstMatch.waitForExistence(timeout: 5))
    }
}
