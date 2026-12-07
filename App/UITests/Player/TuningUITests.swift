import XCTest

/// A song's tuning and capo: shift it to standard tuning, or retune.
final class TuningUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openTuning() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        let tuning = app.buttons["Tuning and capo: Standard"]
        XCTAssertTrue(tuning.waitForExistence(timeout: 10))
        tuning.click()
        // A slow runner can take more than five seconds to show the sheet
        // (the window already disabled under it).
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func choose(_ app: XCUIApplication, tuning name: String) {
        app.sheets.radioButtons[name].click()
    }

    @MainActor
    func testADownTunedSongPlayedInStandardTuningGoesUpAHalfStep() throws {
        // Arrange
        let app = openTuning()
        choose(app, tuning: "E♭ standard (half step down)")

        // Act
        app.sheets.buttons["Play in Standard Tuning (+1)"].click()
        app.sheets.buttons["Done"].click()

        // Assert
        let key = app.staticTexts.matching(
            NSPredicate(format: "label == 'Key' AND value ENDSWITH[c] 'up 1 semitone'"))
        XCTAssertTrue(key.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Tuning and capo: E♭ standard (half step down)"].exists)
    }

    @MainActor
    func testRetuningOpensTheTunerOnTheSongsTuning() throws {
        // Arrange
        let app = openTuning()
        choose(app, tuning: "Drop D")

        // Act
        app.sheets.buttons["Retune to Drop D…"].click()

        // Assert
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(tuner.waitForExistence(timeout: 5))
        XCTAssertTrue(tuner.buttons["Tuning: Drop D"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheTuningSheetPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openTuning()

        // Act & Assert
        try app.auditAccessibility()
    }
}
