import XCTest

/// Today's goals: added, checked off and removed, and counted in the
/// session's summary.
final class GoalsUITests: UITestCase {
    @MainActor
    private func launchToday(
        _ library: FixtureLibrary = FixtureLibrary(songs: ["Song A"])
    ) -> XCUIApplication {
        let app = library.launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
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
        XCTAssertTrue(app.popovers.textFields.firstMatch.appears(within: 5))
        app.popovers.textFields.firstMatch.click()
        app.typeText("Memorize the verse")

        // Act: add, check off, remove
        app.popovers.buttons["Add"].click()
        let goal = app.checkBoxes["Memorize the verse"]
        XCTAssertTrue(goal.appears(within: 5))
        goal.click()
        let checked = (goal.value as? Int) == 1
        app.buttons["Remove Memorize the verse"].click()

        // Assert
        XCTAssertTrue(checked)
        XCTAssertTrue(app.checkBoxes["Memorize the verse"].disappears(within: 5))
    }

    /// While a goal is typed, ⌃⌘↑ is the field's, not Playback's Click
    /// Faster, which dims while a field types (`TextFieldTyping`), so the
    /// click's tempo stays put; with the field closed, it is Click
    /// Faster's again. A helper window takes key over the field as it
    /// begins typing, as AutoFill's suggestions do now and then, and the
    /// field still counts as typing (`UITestFieldHelper`); Escape puts it
    /// away, as it puts them away, and then closes the field.
    @MainActor
    func testWhileAGoalIsTypedClickFastersKeyIsTheFields() throws {
        // Arrange: the goal's field, typed in under a helper, the click at 100
        var library = FixtureLibrary(songs: ["Song A"])
        library.helperTakesKeyOverFields = true
        let app = launchToday(library)
        // Its tempo, or where the bar has no room for that, its button.
        let click = { (words: String) in
            app.groups["PlayerBar"].buttons.matching(
                NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)
            ).firstMatch
        }
        let atHundred = click("Click off: 100 BPM")
        XCTAssertTrue(atHundred.appears(within: 10), "the click at 100")
        app.buttons["Add a Goal…"].click()
        let field = app.popovers.textFields.firstMatch
        XCTAssertTrue(field.appears(within: 5), "the goal's field")
        field.click()
        app.typeText("verse")

        // Act: typing
        app.typeKey(.upArrow, modifierFlags: [.command, .control])

        // Assert: the field's
        XCTAssertEqual(
            field.value as? String, "verse", "the keys reached the field under the helper")
        XCTAssertTrue(atHundred.stays(for: 2), "⌃⌘↑ in the field left the click at 100")

        // Act: the helper put away, then the field closed
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(
            app.windows["Suggestions"].disappears(within: 5), "Escape put the helper away")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(field.disappears(within: 5), "the goal's field closed")
        app.typeKey(.upArrow, modifierFlags: [.command, .control])

        // Assert: Click Faster's
        XCTAssertTrue(click("Click off: 105 BPM").appears(within: 5), "⌃⌘↑ is Click Faster")
    }

    @MainActor
    func testTheSummarySaysHowManyOfTodaysGoalsWereMet() throws {
        // Arrange: two goals, one checked off
        let app = launchToday()
        for text in ["Memorize the verse", "Chorus clean"] {
            app.buttons["Add a Goal…"].click()
            XCTAssertTrue(app.popovers.textFields.firstMatch.appears(within: 5))
            app.popovers.textFields.firstMatch.click()
            app.typeText(text)
            app.popovers.buttons["Add"].click()
            XCTAssertTrue(app.checkBoxes[text].appears(within: 5))
        }
        app.checkBoxes["Chorus clean"].click()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()

        // Act
        app.finishSession()

        // Assert
        XCTAssertTrue(app.sheets.staticTexts["Goals met"].appears(within: 5))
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
        XCTAssertTrue(add.appears(within: 5))
        let suggestion = String(add.label.dropFirst("Add the suggested goal: ".count))

        // Act
        add.click()

        // Assert: it is today's goal, marked as suggested
        XCTAssertTrue(app.checkBoxes[suggestion].appears(within: 5))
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
        XCTAssertTrue(songGoal.appears(within: 5))

        // Act: drills only, a scale chosen, and the drill's goal added
        app.buttons["Remove Song"].click()
        app.checkBoxes["Scale"].click()
        let drillGoal = app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH 'Add the suggested goal: ' "
                    + "AND label ENDSWITH ': 5 clean in a row'")
        ).firstMatch
        XCTAssertTrue(drillGoal.appears(within: 5))
        drillGoal.click()

        // Assert: nothing about a song that isn't today's, and the drill's
        // clean run counted as it's played
        XCTAssertFalse(songGoal.exists)
        XCTAssertTrue(app.staticTexts["best run today: 0 of 5"].appears(within: 5))
    }

    @MainActor
    func testAStuckSongSuggestsATempoToRebuildFrom() throws {
        // Arrange: Song 120 (120 BPM) played on each of six days, never
        // clean faster than 100
        let app = FixtureLibrary(songs: ["Song 120"], stuckAt: ("Song 120", 100)).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))

        // Act: choose it
        app.chooseSong("Song 120")

        // Assert: the card's goal is the one suggestion, 10% of full speed
        // under the tempo stuck at
        let text = "Song 120: 5 clean in a row at 88 BPM"
        let add = app.buttons["Add as today's goal: \(text)"]
        XCTAssertTrue(add.appears(within: 5))
        let suggested = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Add the suggested goal'"))
        XCTAssertEqual(suggested.count, 0)

        // Act: add it
        add.click()

        // Assert: a tempo goal, which the song's clean runs count toward
        XCTAssertTrue(app.checkBoxes[text].appears(within: 5))
        XCTAssertTrue(app.staticTexts["best run today: 0 of 5"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testATempoGoalChecksItselfOffWhenMet() throws {
        // Arrange: Song 120 (120 BPM) chosen, and a goal on it of 5 clean in
        // a row at 100 BPM
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song 120"].click()
        app.sheets.buttons["Done"].click()
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.radioButtons["Tempo"].appears(within: 5))
        app.popovers.radioButtons["Tempo"].click()
        XCTAssertEqual(app.popovers.radioButtons["Song 120"].value as? Int, 1)
        let target = app.popovers.textFields["5 clean in a row at … BPM"]
        XCTAssertTrue(target.appears(within: 5))
        target.doubleClick()
        app.typeText("100")
        app.popovers.buttons["Add"].click()
        let goal = app.checkBoxes["Song 120: 5 clean in a row at 100 BPM"]
        XCTAssertTrue(goal.appears(within: 5))
        XCTAssertEqual(goal.value as? Int, 0)
        XCTAssertTrue(app.staticTexts["best run today: 0 of 5"].exists)

        // Act: a session, the cold run then five clean at the song's 120 BPM
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        for _ in 0..<6 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()

        // Assert: the summary counts it met as it first shows
        XCTAssertTrue(app.sheets.staticTexts["1 of 1"].exists)

        // Act: close the summary
        app.sheets.buttons["Done"].click()

        // Assert: met, so checked off, with the run beside it
        XCTAssertTrue(goal.appears(within: 10))
        XCTAssertEqual(goal.value as? Int, 1)
        XCTAssertTrue(app.staticTexts["best run today: 5 of 5"].exists)
        try app.auditAccessibility()
    }

    /// Along the way, Add a Goal's popover passes the audit while open,
    /// its note on the song's missing tempo showing.
    @MainActor
    func testATempoGoalOnASongWithNoTempoIsAShareOfFullSpeed() throws {
        // Arrange: Song Parts, whose tempo wasn't found, chosen
        let app = FixtureLibrary(songs: ["Song Parts"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.chooseSong("Song Parts")
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.radioButtons["Tempo"].appears(within: 5))

        // Act: a tempo goal
        app.popovers.radioButtons["Tempo"].click()

        // Assert: asked as a share of full speed, saying why, which passes
        // the audit open
        let target = app.popovers.textFields["5 clean in a row at … % of full speed"]
        XCTAssertTrue(target.appears(within: 5))
        let why =
            "Song Parts has no tempo yet, so this goal is a share of full speed. "
            + "To aim at a BPM, open it in the player, which finds its tempo or lets you set one."
        // Past the 128 characters a query by identifier takes
        let said = NSPredicate(format: "label == %@ OR value == %@", why, why)
        XCTAssertTrue(app.popovers.staticTexts.matching(said).firstMatch.exists)
        try app.auditAccessibility()

        // Act: 80 of it
        target.doubleClick()
        app.typeText("80")
        app.popovers.buttons["Add"].click()

        // Assert: kept, and read as the share
        let goal = app.checkBoxes["Song Parts: 5 clean in a row at 80% of full speed"]
        XCTAssertTrue(goal.appears(within: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testAScaleGoalCountsRunsAtTheClicksTempo() throws {
        // Arrange: the scale alone, and a goal on it of 5 clean in a row at
        // 80 BPM, the tempo its step clicks at
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.chooseDrill("Scale")
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.radioButtons["Tempo"].appears(within: 5))
        app.popovers.radioButtons["Tempo"].click()
        app.popovers.textFields["5 clean in a row at … BPM"].doubleClick()
        app.typeText("80")
        app.popovers.buttons["Add"].click()
        let goal = app.checkBoxes["A minor pentatonic, box 1: 5 clean in a row at 80 BPM"]
        XCTAssertTrue(goal.appears(within: 5))

        // Act: the scale step, with five clean runs to its click
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].appears(within: 10))
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Assert
        XCTAssertTrue(goal.appears(within: 10))
        XCTAssertEqual(goal.value as? Int, 1)
    }

    @MainActor
    func testAGoalCanBeForAnyOfTodaysItems() throws {
        // Arrange: Song 120 chosen; a tempo goal offers it and the next scale
        // on the path
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song 120"].click()
        app.sheets.buttons["Done"].click()
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.radioButtons["Tempo"].appears(within: 5))
        app.popovers.radioButtons["Tempo"].click()
        let scale = app.popovers.radioButtons["A minor pentatonic, box 1"]
        XCTAssertTrue(scale.appears(within: 5))

        // Act: the scale at 70 BPM
        scale.click()
        app.popovers.textFields["5 clean in a row at … BPM"].doubleClick()
        app.typeText("70")
        app.popovers.buttons["Add"].click()

        // Assert: named for the scale, with no run yet
        let goal = app.checkBoxes["A minor pentatonic, box 1: 5 clean in a row at 70 BPM"]
        XCTAssertTrue(goal.appears(within: 5))
        XCTAssertTrue(app.staticTexts["best run today: 0 of 5"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testAPartOfASongCanBeTodaysWorkAndOpensLooped() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Parts"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.buttons["Song to work on today: none chosen"].click()
        let chorus = app.sheets.staticTexts["Song Parts, Chorus"]
        XCTAssertTrue(chorus.appears(within: 5))

        // Act: the chorus, then a session
        chorus.click()
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(app.buttons["Song to work on today: Song Parts, Chorus"].exists)
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()

        // Assert: the song opens with the chorus looped
        XCTAssertTrue(app.buttons["Clear Loop"].appears(within: 15))
        try app.auditAccessibility()
    }
}
