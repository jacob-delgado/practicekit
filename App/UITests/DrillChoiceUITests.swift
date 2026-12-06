import XCTest

/// Which drill: a scale in the key, type and position chosen, or two chords
/// chosen to change between, with no song needed.
final class DrillChoiceUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Picks `item` from the segments or radio buttons named `label` in the
    /// open sheet.
    @MainActor
    private func pick(_ item: String, in label: String, _ app: XCUIApplication) {
        app.sheets.radioGroups.matching(identifier: label).firstMatch.radioButtons[item].click()
    }

    @MainActor
    func testAChosenScaleAndPositionIsTheScalePracticedAndJournaled() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act: F major, position 3, for five minutes
        app.buttons["Choose Scale…"].click()
        XCTAssertTrue(
            app.sheets.radioGroups.matching(identifier: "Key").firstMatch.waitForExistence(
                timeout: 5))
        pick("F", in: "Key", app)
        pick("Major", in: "Type", app)
        pick("3", in: "Position", app)
        try app.auditAccessibility()
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: the step is that scale
        XCTAssertTrue(app.staticTexts["F major"].waitForExistence(timeout: 10))
        let place = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Position 3.' OR label BEGINSWITH 'Position 3.'"))
        XCTAssertTrue(place.firstMatch.exists)

        // Act: finish, and open the journal
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].waitForExistence(timeout: 10))
        app.buttons["Expand All"].click()

        // Assert: the journal says which scale
        let line = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@ OR label BEGINSWITH %@",
                "Scale, F major, position 3", "Scale, F major, position 3"))
        XCTAssertTrue(line.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testTwoChordsWithoutASongDrillTheirChange() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act: chord changes with no song asks for two chords; A to D
        app.chooseDrill("Chord changes")
        XCTAssertTrue(
            app.sheets.radioGroups.matching(identifier: "From").firstMatch.waitForExistence(
                timeout: 5))
        pick("A", in: "From", app)
        pick("D", in: "To", app)
        try app.auditAccessibility()
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: the step is that change
        XCTAssertTrue(app.staticTexts["A to D"].waitForExistence(timeout: 10))

        // Act: a minute on it (two seconds under test), one clean change
        app.radioButtons["2. Practice Changes"].click()
        // Paused, the minute can't start
        app.typeKey("p", modifierFlags: [.command, .option])
        XCTAssertFalse(app.buttons["Start the Minute"].isEnabled)
        app.typeKey("p", modifierFlags: [.command, .option])
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(
            app.staticTexts["Time. How many clean changes?"].waitForExistence(timeout: 10))
        app.incrementArrows.firstMatch.click()
        app.buttons["Save"].click()

        // Assert
        let saved = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Saved 1.'"))
        XCTAssertTrue(saved.firstMatch.waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }
}
