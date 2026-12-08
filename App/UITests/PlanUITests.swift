import XCTest

/// The plan before it starts: seen as tiles, changed in Edit Plan, and
/// approved by starting it.
final class PlanUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// On Today: the warm-up and the scale, no song, for five minutes.
    @MainActor
    private func planDrills(_ app: XCUIApplication) {
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseDrill("Warm-up")
        app.chooseDrill("Scale")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Your 5-minute plan"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testPastAnHourAndAHalfPlansTheFirstOfTwoSittings() throws {
        // Arrange: Song A, an hour
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["60 min"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Your 60-minute plan"].waitForExistence(timeout: 5))

        // Act: Other, up to 91 minutes
        app.descendants(matching: .any)["Other"].firstMatch.click()
        let more = app.steppers.firstMatch.incrementArrows.firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        for _ in 0..<31 { more.click() }

        // Assert: the plan is the first sitting, with the break before the
        // second said
        XCTAssertTrue(app.staticTexts["91 minutes"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Your 46-minute plan"].waitForExistence(timeout: 5))
        let note =
            "Over 90 minutes is better as two sittings. This plan is the first 46 minutes; then take at least 90 minutes off the guitar, and plan the other 45."
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", note, note))
                .firstMatch.exists)
    }

    @MainActor
    func testEditingAStepsMinutesChangesTheTotalAndResetGoesBack() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        planDrills(app)

        // Act: from the Session menu, a minute more on the scale
        app.menuBarItems["Session"].click()
        app.menuItems["Edit Plan…"].click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Edit Plan"].waitForExistence(timeout: 5))
        try app.auditAccessibility()
        sheet.steppers["Scale minutes"].incrementArrows.firstMatch.click()
        XCTAssertTrue(sheet.staticTexts["Your 6-minute plan"].waitForExistence(timeout: 5))
        sheet.buttons["Done"].click()

        // Assert: the plan is six minutes, and can go back
        XCTAssertTrue(app.staticTexts["Your 6-minute plan"].waitForExistence(timeout: 5))
        let reset = app.buttons["Reset to Suggested"]
        XCTAssertTrue(reset.exists)
        reset.click()
        XCTAssertTrue(app.staticTexts["Your 5-minute plan"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Reset to Suggested"].exists)
    }

    @MainActor
    func testTheSessionRunsThePlanInTheOrderEdited() throws {
        // Arrange: warm-up first, as suggested
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        planDrills(app)

        // Act: the scale first, then start
        app.buttons["Edit Plan…"].click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.buttons["Move Scale Up"].waitForExistence(timeout: 5))
        sheet.buttons["Move Scale Up"].click()
        sheet.buttons["Done"].click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: the session opens on the scale
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testAPlanUnderFiveMinutesCantBeKept() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        planDrills(app)

        // Act: take the warm-up out, leaving less than five minutes
        app.buttons["Edit Plan…"].click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.buttons["Remove Warm-up"].waitForExistence(timeout: 5))
        sheet.buttons["Remove Warm-up"].click()

        // Assert: Done waits for five minutes; Cancel keeps the plan
        XCTAssertTrue(sheet.staticTexts["A session is at least 5 minutes."].exists)
        XCTAssertFalse(sheet.buttons["Done"].isEnabled)
        sheet.buttons["Cancel"].click()
        XCTAssertTrue(app.staticTexts["Your 5-minute plan"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testEditsSurviveLeavingTodayAndComingBack() throws {
        // Arrange: a minute more on the scale
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        planDrills(app)
        app.buttons["Edit Plan…"].click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.steppers["Scale minutes"].waitForExistence(timeout: 5))
        sheet.steppers["Scale minutes"].incrementArrows.firstMatch.click()
        sheet.buttons["Done"].click()
        XCTAssertTrue(app.staticTexts["Your 6-minute plan"].waitForExistence(timeout: 5))

        // Act: to the journal and back
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: still as edited
        XCTAssertTrue(app.staticTexts["Your 6-minute plan"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Reset to Suggested"].exists)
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
        for step in ["Tune", "Hear it first", "Song", "Eyes closed"] {
            let remove = sheet.buttons["Remove \(step)"]
            if remove.exists { remove.click() }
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
}
