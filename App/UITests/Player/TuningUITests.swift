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

    /// Chooses how the song was recorded, showing its choices first:
    /// hidden, it says the tuning chosen.
    @MainActor
    private func choose(_ app: XCUIApplication, tuning name: String) {
        let change = app.sheets.buttons["Change how the song was recorded"]
        XCTAssertTrue(change.waitForExistence(timeout: 5))
        change.click()
        let tuning = app.sheets.radioButtons[name]
        XCTAssertTrue(tuning.waitForExistence(timeout: 5))
        tuning.click()
    }

    @MainActor
    func testADownTunedSongPlayedInStandardTuningGoesUpAHalfStep() throws {
        // Arrange
        let app = openTuning()
        choose(app, tuning: "E♭ standard (half step down)")

        // Act
        app.sheets.buttons["Shift the Song Up 1 Fret"].click()
        app.sheets.buttons["Done"].click()

        // Assert
        let key = app.staticTexts.matching(
            NSPredicate(format: "label == 'Key' AND value ENDSWITH[c] 'up 1 fret'"))
        XCTAssertTrue(key.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Tuning and capo: E♭ standard (half step down)"].exists)
    }

    @MainActor
    func testACapoOfYourOwnLeavesTheSongInItsKey() throws {
        // Arrange
        let app = openTuning()
        XCTAssertTrue(app.sheets.buttons["Play As Recorded"].exists)

        // Act
        app.sheets.buttons["Raise Your capo"].click()
        app.sheets.buttons["Raise Your capo"].click()

        // Assert: what to play, and no shift on offer
        let staysInKey = NSPredicate(
            format: "label CONTAINS 'the song stays in' OR value CONTAINS 'the song stays in'")
        let advice = app.sheets.staticTexts.matching(staysInKey).firstMatch
        XCTAssertTrue(advice.waitForExistence(timeout: 5))
        XCTAssertFalse(app.sheets.buttons["Play As Recorded"].exists)
        let shift = app.sheets.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Shift the Song'"))
        XCTAssertFalse(shift.firstMatch.exists)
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

    @MainActor
    func testEscapeClosesTheTuningSheet() throws {
        // Arrange
        let app = openTuning()

        // Act
        app.typeKey(.escape, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.sheets.firstMatch.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testDeleteInTheTuningSheetCountsNoMiss() throws {
        // Arrange: after the cold run, two misses in a row, one short of
        // the coach's help
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 10))
        app.buttons["Miss"].click()
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey("t", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: Delete in the sheet, then close it
        app.typeKey(.delete, modifierFlags: [])
        sheet.buttons["Done"].click()

        // Assert: still two, so the next miss is the third
        XCTAssertFalse(app.staticTexts["Three misses in a row"].waitForExistence(timeout: 2))
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Three misses in a row"].waitForExistence(timeout: 5))
    }
}
