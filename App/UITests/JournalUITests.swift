import XCTest

final class JournalUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Practices one short session, rated Good with a note, and opens the
    /// journal.
    @MainActor
    private func practiceThenOpenJournal() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["It was clean"].waitForExistence(timeout: 10))
        app.buttons["It was clean"].click()
        app.typeKey(.return, modifierFlags: [])
        app.typeKey(.delete, modifierFlags: [])
        app.toolbars.buttons["Finish"].click()
        app.sheets.buttons["Good"].click()
        app.sheets.textFields.firstMatch.click()
        app.typeText("Chorus change still slow")
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func testAPracticedDayOpensToItsSession() throws {
        // Arrange
        let app = practiceThenOpenJournal()

        // Act
        app.buttons["Expand All"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["One item: 1 clean, 1 missed"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["“Chorus change still slow”"].exists)
        XCTAssertTrue(app.staticTexts["Week 1 of 12, block 1"].exists)
    }

    @MainActor
    func testTheJournalPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = practiceThenOpenJournal()
        app.buttons["Expand All"].click()

        // Act & Assert
        try app.auditAccessibility()
    }
}
