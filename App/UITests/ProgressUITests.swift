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

    @MainActor
    func testARatedSessionShowsInHowSessionsFelt() throws {
        // Arrange: one short session, rated Good
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Finish"].waitForExistence(timeout: 10))
        app.buttons["Finish"].click()
        app.sheets.buttons["Good: the session"].click()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: this week's bar, one good session, as VoiceOver reads it
        XCTAssertTrue(app.staticTexts["How sessions felt"].waitForExistence(timeout: 5))
        let good = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH 'Week of ' AND label ENDSWITH ' Good'"))
        XCTAssertTrue(good.firstMatch.waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testACleanRepOnASongChartsItsTempo() throws {
        // Arrange: a session on Song 120 (its tempo known: 120 BPM), one
        // clean rep at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song 120"].click()
        app.sheets.buttons["Done"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["It was clean"].waitForExistence(timeout: 10))
        app.buttons["It was clean"].click()
        app.buttons["Finish"].click()
        app.sheets.buttons["Good: the session"].click()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: charted at 120, with full speed as the goal
        XCTAssertTrue(
            app.staticTexts["Best clean tempo: Song 120"].waitForExistence(timeout: 10))
        let chart = app.descendants(matching: .any)["Chart: Best clean tempo: Song 120"]
        XCTAssertTrue(chart.exists)
        try app.auditAccessibility()
    }
}
