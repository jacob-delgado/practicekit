import XCTest

/// Edit Plan: headed as Today heads the plan, and its steps moved and
/// removed as a Mac list's rows are.
final class EditPlanUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Today planning five minutes of the warm-up and the scale.
    @MainActor
    private func planningDrills() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseDrill("Warm-up")
        app.chooseDrill("Scale")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Your 5-minute plan"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    func testRemoveStepWaitsForAStepToBeSelected() throws {
        // Arrange
        let app = planningDrills()

        // Act: open Edit Plan
        app.buttons["Edit Plan…"].click()

        // Assert: nothing selected, so nothing to move or remove, and a
        // line says why; no row has a remove button of its own
        let sheet = app.sheets.firstMatch
        let hint = sheet.staticTexts["Select a step to move or remove it."]
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
        XCTAssertFalse(sheet.buttons["Remove Step"].isEnabled)
        XCTAssertFalse(sheet.buttons["Move Down"].isEnabled)
        XCTAssertFalse(sheet.buttons["Remove Warm-up"].exists)
        try app.auditAccessibility()

        // Act: the warm-up selected and removed
        sheet.staticTexts["Warm-up"].click()
        sheet.buttons["Remove Step"].click()

        // Assert: the warm-up gone and the scale selected in its place;
        // the plan's last step stays
        XCTAssertTrue(sheet.staticTexts["Warm-up"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(hint.exists)
        XCTAssertFalse(sheet.buttons["Remove Step"].isEnabled)
    }

    @MainActor
    func testAStepIsRemovedFromItsContextMenu() throws {
        // Arrange
        let app = planningDrills()
        app.buttons["Edit Plan…"].click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Scale"].waitForExistence(timeout: 5))

        // Act
        sheet.staticTexts["Scale"].rightClick()
        app.menuItems["Remove Step"].click()

        // Assert
        XCTAssertTrue(sheet.staticTexts["Scale"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(sheet.staticTexts["Warm-up"].exists)
    }

    @MainActor
    func testAPlanUnderFiveMinutesCantBeKept() throws {
        // Arrange
        let app = planningDrills()

        // Act: the warm-up selected and taken out by the Delete key,
        // leaving less than five minutes
        app.buttons["Edit Plan…"].click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Warm-up"].waitForExistence(timeout: 5))
        sheet.staticTexts["Warm-up"].click()
        app.typeKey(.delete, modifierFlags: [])

        // Assert: Done waits for five minutes; Cancel keeps the plan
        XCTAssertTrue(
            sheet.staticTexts["A session is at least 5 minutes."].waitForExistence(timeout: 5))
        XCTAssertFalse(sheet.buttons["Done"].isEnabled)
        sheet.buttons["Cancel"].click()
        XCTAssertTrue(app.staticTexts["Your 5-minute plan"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheSongsChangesNeedNoSongStep() throws {
        // Arrange: Song A and its changes, then every song step taken out
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["30 min"].firstMatch.click()
        app.buttons["Edit Plan…"].click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Edit Plan"].waitForExistence(timeout: 5))
        for step in ["Tune", "Hear it first", "Cold run", "Song", "Eyes closed"] {
            let row = sheet.staticTexts[step]
            guard row.exists else { continue }
            row.click()
            sheet.buttons["Remove Step"].click()
        }
        sheet.buttons["Done"].click()

        // Act
        app.toolbars.buttons["Start Session"].click()

        // Assert: the changes step (first, now) drills the song's chords
        XCTAssertTrue(app.radioButtons["2. Practice Changes"].waitForExistence(timeout: 10))
        let missing = app.staticTexts.matching(
            NSPredicate(
                format: "value CONTAINS 'chord changes isn' OR label CONTAINS 'chord changes isn'"))
        XCTAssertFalse(missing.firstMatch.exists)
    }

    @MainActor
    func testEditPlanHeadsAFirstSittingAsTodayDoes() throws {
        // Arrange: Song A for 91 minutes, the first of two sittings
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["60 min"].firstMatch.click()
        app.descendants(matching: .any)["Other"].firstMatch.click()
        let more = app.buttons["More Minutes"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        for _ in 0..<31 { more.click() }
        XCTAssertTrue(
            app.staticTexts["First sitting: 46 of your 91 minutes"].waitForExistence(timeout: 5))

        // Act
        app.buttons["Edit Plan…"].click()

        // Assert: the day's minutes kept in the heading, not lost to the
        // sitting's
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(
            sheet.staticTexts["First sitting: 46 of your 91 minutes"].waitForExistence(timeout: 5))
        XCTAssertFalse(sheet.staticTexts["Your 46-minute plan"].exists)
    }
}
