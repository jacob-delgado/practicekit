import XCTest

/// Today's goals: added, checked off and removed, and counted in the
/// session's summary.
final class GoalsUITests: XCTestCase {
    @MainActor
    private func launchToday() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func choose(_ length: String, in app: XCUIApplication) {
        app.descendants(matching: .any)[length].firstMatch.click()
    }

    @MainActor
    func testAGoalIsAddedCheckedOffAndRemoved() throws {
        // Arrange
        let app = launchToday()
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.textFields.firstMatch.waitForExistence(timeout: 5))
        app.popovers.textFields.firstMatch.click()
        app.typeText("Memorize the verse")

        // Act: add, check off, remove
        app.popovers.buttons["Add"].click()
        let goal = app.checkBoxes["Memorize the verse"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        goal.click()
        let checked = (goal.value as? Int) == 1
        app.buttons["Remove Memorize the verse"].click()

        // Assert
        XCTAssertTrue(checked)
        XCTAssertFalse(app.checkBoxes["Memorize the verse"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testTheSummarySaysHowManyOfTodaysGoalsWereMet() throws {
        // Arrange: two goals, one checked off
        let app = launchToday()
        for text in ["Memorize the verse", "Chorus clean"] {
            app.buttons["Add a Goal…"].click()
            XCTAssertTrue(app.popovers.textFields.firstMatch.waitForExistence(timeout: 5))
            app.popovers.textFields.firstMatch.click()
            app.typeText(text)
            app.popovers.buttons["Add"].click()
            XCTAssertTrue(app.checkBoxes[text].waitForExistence(timeout: 5))
        }
        app.checkBoxes["Chorus clean"].click()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()

        // Act
        app.finishSession()

        // Assert
        XCTAssertTrue(app.sheets.staticTexts["Goals met"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.staticTexts["1 of 2"].exists)
    }

    @MainActor
    func testTheSuggestedGoalIsAddedWithOneClick() throws {
        // Arrange: a song and no goals yet, so PracticeKit suggests one
        let app = launchToday()
        app.chooseSong("Song A")
        let add = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Add the suggested goal: Play the hardest part'")
        ).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        let suggestion = String(add.label.dropFirst("Add the suggested goal: ".count))

        // Act
        add.click()

        // Assert: it is today's goal, marked as suggested
        XCTAssertTrue(app.checkBoxes[suggestion].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["suggested by PracticeKit"].exists)
    }

    @MainActor
    func testWithoutASongADrillGoalIsSuggested() throws {
        // Arrange: Song A chosen, and its goal suggested
        let app = launchToday()
        app.chooseSong("Song A")
        let songGoal = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Add the suggested goal: Play the hardest part'")
        ).firstMatch
        XCTAssertTrue(songGoal.waitForExistence(timeout: 5))

        // Act: drills only, a scale chosen, and the drill's goal added
        app.buttons["Remove Song"].click()
        app.checkBoxes["Scale"].click()
        let drillGoal = app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH 'Add the suggested goal: Play ' "
                    + "AND label ENDSWITH ', 5 times clean in a row'")
        ).firstMatch
        XCTAssertTrue(drillGoal.waitForExistence(timeout: 5))
        drillGoal.click()

        // Assert: nothing about a song that isn't today's, and the drill's
        // clean run counted as it's played
        XCTAssertFalse(songGoal.exists)
        XCTAssertTrue(app.staticTexts["best run today: 0 of 5"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAStuckSongSuggestsATempoToRebuildFrom() throws {
        // Arrange: Song 120 (120 BPM) played on each of six days, never
        // clean faster than 100
        let app = FixtureLibrary(songs: ["Song 120"], stuckAt: ("Song 120", 100)).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act: choose it
        app.chooseSong("Song 120")

        // Assert: the card's goal is the one suggestion, 10% of full speed
        // under the tempo stuck at
        let text = "Song 120: 5 clean in a row at 88 BPM, the whole song"
        let add = app.buttons["Add as today's goal: \(text)"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        let suggested = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Add the suggested goal'"))
        XCTAssertEqual(suggested.count, 0)

        // Act: add it
        add.click()

        // Assert: a tempo goal, which the song's clean runs count toward
        XCTAssertTrue(app.checkBoxes[text].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["best run today: 0 of 5"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testATempoGoalChecksItselfOffWhenMet() throws {
        // Arrange: Song 120 (120 BPM) chosen, and a goal on it of 5 clean in
        // a row at 100 BPM
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song 120"].click()
        app.sheets.buttons["Done"].click()
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.radioButtons["Tempo"].waitForExistence(timeout: 5))
        app.popovers.radioButtons["Tempo"].click()
        XCTAssertEqual(app.popovers.radioButtons["Song 120"].value as? Int, 1)
        let target = app.popovers.textFields["5 clean in a row at … BPM"]
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        target.doubleClick()
        app.typeText("100")
        app.popovers.buttons["Add"].click()
        let goal = app.checkBoxes["Song 120: 5 clean in a row at 100 BPM"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        XCTAssertEqual(goal.value as? Int, 0)
        XCTAssertTrue(app.staticTexts["best run today: 0 of 5"].exists)

        // Act: a session, the cold run then five clean at the song's 120 BPM
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        for _ in 0..<6 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Assert: met, so checked off, with the run beside it
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        XCTAssertEqual(goal.value as? Int, 1)
        XCTAssertTrue(app.staticTexts["best run today: 5 of 5"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testAScaleGoalCountsRunsAtTheClicksTempo() throws {
        // Arrange: the scale alone, and a goal on it of 5 clean in a row at
        // 80 BPM, the tempo its step clicks at
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseDrill("Scale")
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.radioButtons["Tempo"].waitForExistence(timeout: 5))
        app.popovers.radioButtons["Tempo"].click()
        app.popovers.textFields["5 clean in a row at … BPM"].doubleClick()
        app.typeText("80")
        app.popovers.buttons["Add"].click()
        let goal = app.checkBoxes["A minor pentatonic, position 1: 5 clean in a row at 80 BPM"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))

        // Act: the scale step, with five clean runs to its click
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].waitForExistence(timeout: 10))
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Assert
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        XCTAssertEqual(goal.value as? Int, 1)
    }

    @MainActor
    func testAGoalCanBeForAnyOfTodaysItems() throws {
        // Arrange: Song 120 chosen; a tempo goal offers it and the next scale
        // on the path
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song 120"].click()
        app.sheets.buttons["Done"].click()
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.radioButtons["Tempo"].waitForExistence(timeout: 5))
        app.popovers.radioButtons["Tempo"].click()
        let scale = app.popovers.radioButtons["A minor pentatonic, position 1"]
        XCTAssertTrue(scale.waitForExistence(timeout: 5))

        // Act: the scale at 70 BPM
        scale.click()
        app.popovers.textFields["5 clean in a row at … BPM"].doubleClick()
        app.typeText("70")
        app.popovers.buttons["Add"].click()

        // Assert: named for the scale, with no run yet
        let goal = app.checkBoxes["A minor pentatonic, position 1: 5 clean in a row at 70 BPM"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["best run today: 0 of 5"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testAPartOfASongCanBeTodaysWorkAndOpensLooped() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Parts"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.buttons["Song to work on today: none chosen"].click()
        let chorus = app.sheets.staticTexts["Song Parts, Chorus"]
        XCTAssertTrue(chorus.waitForExistence(timeout: 5))

        // Act: the chorus, then a session
        chorus.click()
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(app.buttons["Song to work on today: Song Parts, Chorus"].exists)
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()

        // Assert: the song opens with the chorus looped
        XCTAssertTrue(app.buttons["Clear Loop"].waitForExistence(timeout: 15))
        try app.auditAccessibility()
    }
}
