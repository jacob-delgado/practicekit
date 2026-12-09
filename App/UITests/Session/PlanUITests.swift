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

    /// The plan's tile for the step titled `title`: "Song, 9 minutes, Song A".
    @MainActor
    private func tile(
        _ title: String, in app: XCUIApplication, minutes: Int? = nil
    )
        -> XCUIElement
    {
        app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@",
                "\(title), " + (minutes.map { "\($0) minutes" } ?? ""))
        ).firstMatch
    }

    /// The app, with a planned minute lasting `minute` seconds, planning
    /// 91 minutes on Song A: the first of two sittings.
    @MainActor
    private func planningNinetyOneMinutes(minute: String = "60") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["PRACTICEKIT_UI_TEST_MINUTE"] = minute
        _ = FixtureLibrary(songs: ["Song A"]).launch(app)
        app.chooseSong("Song A")
        app.descendants(matching: .any)["60 min"].firstMatch.click()
        app.descendants(matching: .any)["Other"].firstMatch.click()
        let more = app.buttons["More Minutes"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        for _ in 0..<31 { more.click() }
        XCTAssertTrue(
            app.staticTexts["First sitting: 46 of your 91 minutes"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    func testComingBackAfterTheFirstSittingPlansTheSecond() throws {
        // Arrange: a minute lasts a second
        let app = planningNinetyOneMinutes(minute: "1")

        // Act: the first sitting, past the shortest session, then back
        app.toolbars.buttons["Start Session"].click()
        _ = XCTWaiter.wait(
            for: [XCTestExpectation(description: "the shortest session, 5 s here")], timeout: 6)
        app.stopSession()
        app.sheets.buttons["Done"].click()

        // Assert: the other 45 planned, said as the second sitting
        XCTAssertTrue(
            app.staticTexts["Second sitting: 45 of your 91 minutes"].waitForExistence(timeout: 10))
        let note = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
                "The second sitting of your 91 minutes", "The second sitting of your 91 minutes"))
        XCTAssertTrue(note.firstMatch.exists)

        // Act: the second sitting, then back to Today
        app.toolbars.buttons["Start Session"].click()
        app.stopSession()
        app.sheets.buttons["Done"].click()

        // Assert: the day's plan done, a length to choose again
        XCTAssertTrue(
            app.staticTexts["Choose what to work on and how long, and your plan appears here."]
                .waitForExistence(timeout: 10))
    }

    @MainActor
    func testAFirstSittingStoppedAtOnceLeavesTheDayToPlanAfresh() throws {
        // Arrange
        let app = planningNinetyOneMinutes()

        // Act: started by mistake, stopped at once
        app.toolbars.buttons["Start Session"].click()
        app.stopSession()
        app.sheets.buttons["Done"].click()

        // Assert: no second sitting waiting
        XCTAssertTrue(
            app.staticTexts["Choose what to work on and how long, and your plan appears here."]
                .waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Second sitting: 45 of your 91 minutes"].exists)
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
        let more = app.buttons["More Minutes"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        for _ in 0..<31 { more.click() }

        // Assert: the plan is the first sitting, of all the day's minutes,
        // with the break before the second said
        XCTAssertTrue(
            app.staticTexts["First sitting: 46 of your 91 minutes"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["Minutes"].value as? String, "91 minutes")
        let note =
            "Over 90 minutes is better as two sittings. This plan is the first 46 minutes; then take at least 90 minutes off the guitar, and come back to Today for the other 45."
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", note, note))
                .firstMatch.exists)
    }

    @MainActor
    func testALaterSittingOnTheSameSongIsntPlannedToHearItFirst() throws {
        // Arrange: a first sitting on Song A, its cold run played
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession()
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        app.stopSession()
        app.sheets.buttons["Done"].click()

        // Act: 15 minutes on it again
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()

        // Assert: the plan plays it without hearing it first
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].waitForExistence(timeout: 5))
        XCTAssertTrue(tile("Song", in: app).exists)
        XCTAssertFalse(tile("Hear it first", in: app).exists)
    }

    /// The app opened on the tuner, left by `key`: Return for in tune,
    /// Escape to skip; then 15 minutes on Song A from Today.
    @MainActor
    private func planningAfterTheLaunchTuner(leftBy key: XCUIKeyboardKey) -> XCUIApplication {
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].waitForExistence(timeout: 10))
        app.typeKey(key, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Today"].click()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        return app
    }

    @MainActor
    func testAGuitarTunedAtLaunchIsntPlannedToTuneAgain() throws {
        // Act: in tune at launch, then a plan
        let app = planningAfterTheLaunchTuner(leftBy: .return)

        // Assert: no Tune step, the rest given its minutes
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].waitForExistence(timeout: 5))
        XCTAssertTrue(tile("Hear it first", in: app).exists)
        XCTAssertFalse(tile("Tune", in: app).exists)
    }

    @MainActor
    func testSkippingTheLaunchTunerStillPlansToTune() throws {
        // Act: the launch tuner skipped, then a plan
        let app = planningAfterTheLaunchTuner(leftBy: .escape)

        // Assert
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].waitForExistence(timeout: 5))
        XCTAssertTrue(tile("Tune", in: app).exists)
    }

    @MainActor
    func testALongDayCanBePlannedAsOneSittingAndSplitAgain() throws {
        // Arrange
        let app = planningNinetyOneMinutes()

        // Act: from the segments under the plan
        app.radioButtons["One Sitting"].click()

        // Assert: all 91 minutes, with a real break near the hour, and the
        // way chosen showing
        XCTAssertTrue(app.staticTexts["Your 91-minute plan"].waitForExistence(timeout: 5))
        XCTAssertTrue(tile("Break", in: app, minutes: 20).exists)
        XCTAssertEqual(app.radioButtons["One Sitting"].value as? Int, 1)
        try app.auditAccessibility()

        // Act: from the Session menu
        app.menuBarItems["Session"].click()
        app.menuItems["Plan as Two Sittings"].click()

        // Assert: the first of two again
        XCTAssertTrue(
            app.staticTexts["First sitting: 46 of your 91 minutes"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.radioButtons["Two Sittings"].value as? Int, 1)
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
        sheet.buttons["More Scale Minutes"].click()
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

        // Act: the scale selected and moved up by its keys, then start
        app.buttons["Edit Plan…"].click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Scale"].waitForExistence(timeout: 5))
        XCTAssertFalse(sheet.buttons["Move Up"].isEnabled)
        sheet.staticTexts["Scale"].click()
        app.typeKey(.upArrow, modifierFlags: [.option, .command])
        sheet.buttons["Done"].click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: the session opens on the scale
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testEditPlanShowsEveryStepOfAFullPlan() throws {
        // Arrange: Song A, every drill, half an hour: nine steps
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")
        for drill in ["Warm-up", "Scale", "Chord changes"] { app.chooseDrill(drill) }
        app.descendants(matching: .any)["30 min"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Your 30-minute plan"].waitForExistence(timeout: 5))

        // Act
        app.buttons["Edit Plan…"].click()

        // Assert: on the smallest screen, all nine in sight, none scrolled
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Edit Plan"].waitForExistence(timeout: 5))
        let steps = [
            "Tune", "Hear it first", "Warm-up", "Scale", "Cold run", "Chord changes", "Song",
            "Review", "Eyes closed",
        ]
        for step in steps {
            XCTAssertTrue(sheet.staticTexts[step].isHittable, "\(step) is in sight")
        }
        XCTAssertTrue(sheet.buttons["Done"].isHittable)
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
        XCTAssertTrue(sheet.buttons["More Scale Minutes"].waitForExistence(timeout: 5))
        sheet.buttons["More Scale Minutes"].click()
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
        for step in ["Tune", "Hear it first", "Cold run", "Song", "Eyes closed"] {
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
