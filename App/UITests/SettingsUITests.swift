import XCTest

final class SettingsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openSettings(songs: [String] = ["Song A", "Song B"]) -> XCUIApplication {
        let app = FixtureLibrary(songs: songs).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["Library"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func testBothTabsPassTheAccessibilityAudit() throws {
        // Arrange
        let app = openSettings()

        // Act & Assert
        app.toolbars.buttons["General"].click()
        try app.auditAccessibility()
        app.toolbars.buttons["Library"].click()
        XCTAssertTrue(app.staticTexts["Space Used"].waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testDeletingStemsAsksFirstThenTheSongCannotPlay() throws {
        // Arrange
        let app = openSettings()
        app.toolbars.buttons["Library"].click()
        let delete = app.buttons["Delete Stems of Song B"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10))

        // Act
        delete.click()
        let confirm = app.buttons["Delete Stems"]
        let asked = confirm.waitForExistence(timeout: 5)
        confirm.click()
        Self.closeSettings(in: app)
        app.outlines["Songs"].staticTexts["Song B"].click()

        // Assert
        XCTAssertTrue(asked, "deleting stems asks first")
        XCTAssertTrue(app.staticTexts["Stems Not Found"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testTurningOffTheBreakTakesItOutOfLongSessions() throws {
        // Arrange
        let app = openSettings(songs: ["Song A"])
        app.toolbars.buttons["General"].click()
        let breaks = app.checkBoxes.matching(
            NSPredicate(format: "label BEGINSWITH 'Plan a break in long sessions'")
        ).firstMatch
        XCTAssertTrue(breaks.waitForExistence(timeout: 5))

        // Act
        breaks.click()
        Self.closeSettings(in: app)
        app.descendants(matching: .any)["45 min"].firstMatch.click()

        // Assert
        XCTAssertTrue(app.staticTexts["Tune"].waitForExistence(timeout: 5), "the plan is shown")
        XCTAssertFalse(app.staticTexts["Break"].exists)
    }

    /// Closes the Settings window with its close button: Command-W could
    /// close the main window if it became key.
    @MainActor
    private static func closeSettings(in app: XCUIApplication) {
        let settings = app.windows["com_apple_SwiftUI_Settings_window"]
        settings.buttons[XCUIIdentifierCloseWindow].click()
    }
}
