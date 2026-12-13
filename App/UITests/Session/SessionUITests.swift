import XCTest

final class SessionUITests: UITestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launchToday() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        return app
    }

    @MainActor
    private func choose(_ length: String, in app: XCUIApplication) {
        app.descendants(matching: .any)[length].firstMatch.click()
    }

    @MainActor
    func testStartSessionWaitsForALength() throws {
        // Arrange
        let app = launchToday()
        let start = app.toolbars.buttons["Start Session"]
        let disabledAtFirst = !start.isEnabled

        // Act: a length alone isn't enough; what to work on too
        choose("15 min", in: app)
        let disabledWithALength = !start.isEnabled
        app.chooseDrill("Scale")

        // Assert
        XCTAssertTrue(disabledAtFirst)
        XCTAssertTrue(disabledWithALength)
        XCTAssertTrue(start.isEnabled)
    }

    @MainActor
    func testCleanIsSaidBesideCleanAndMiss() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        let clean =
            "Clean: right notes, each clear, no stray strings, in time, no stops."

        // Act: start
        app.toolbars.buttons["Start Session"].click()

        // Assert: said with the cold run
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        XCTAssertTrue(app.staticTexts["\(clean) Unsure? Call it a miss."].exists)

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: said with the reps after it
        XCTAssertTrue(app.staticTexts["Next: 5 clean in a row"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["\(clean) Unsure? Call it a miss."].exists)
    }

    @MainActor
    func testThePlayThroughIsOfTheSongPracticedLast() throws {
        // Arrange: a session on Song B, saved
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        app.startSession("5 min", song: "Song B")
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act: plan 15 minutes on Song A
        app.chooseSong("Song A")
        choose("15 min", in: app)

        // Assert: the plan plays Song B through, not learned, so not a
        // review; its tile read as text
        let review = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Play-through, ' AND value ENDSWITH ', Song B'"))
        XCTAssertTrue(review.firstMatch.appears(within: 5))

        // Act: start, and on to the play-through
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }

        // Assert: the step shows Song B's player, to play it through
        let step = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Step 4 of 5: Play-through'"))
        XCTAssertTrue(step.firstMatch.appears(within: 5))
        XCTAssertTrue(app.buttons["Record"].appears(within: 10))
    }

    @MainActor
    func testAFiveMinuteSessionPassesAfterFiveCleanAndIsSaved() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))

        // Act: cold run, five clean, finish and rate it
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        let passed = app.staticTexts["Passed: 5 clean in a row."].appears(within: 5)
        app.finishSession()
        let ratings = ["Too Hard", "About Right", "Too Easy"].filter {
            app.sheets.radioButtons[$0].exists
        }
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()

        // Assert: passed, rated by how it went, and today now counts as a
        // practice day
        XCTAssertTrue(passed)
        XCTAssertEqual(ratings, ["Too Hard", "About Right", "Too Easy"])
        XCTAssertTrue(
            app.staticTexts["1 of the 5 practice days to aim for"].appears(within: 10))
    }

    @MainActor
    func testALaterSittingAsksForItsFirstRunNotTheColdRun() throws {
        // Arrange: a first sitting on Song A, its cold run played
        let app = launchToday()
        app.startSession()
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        app.stopSession()
        let firstNamesTheColdRun = app.sheets.staticTexts["Cold run"].exists
        app.sheets.buttons["Done"].click()

        // Act: a second sitting on the same song, its first run played
        app.startSession()
        let asked = app.staticTexts[
            "First run: play it once, straight through. It counts toward 5 clean in a row."
        ]
        .appears(within: 10)
        app.buttons["Clean"].click()
        app.stopSession()

        // Assert: asked for, and saved as, the sitting's first run
        XCTAssertTrue(firstNamesTheColdRun)
        XCTAssertTrue(asked)
        XCTAssertTrue(app.sheets.staticTexts["First run"].exists)
        XCTAssertTrue(app.sheets.staticTexts["Clean"].exists)
    }

    @MainActor
    func testTodayPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = launchToday()
        choose("20 min", in: app)

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testASessionWithHelpOfferedPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 10))
        app.buttons["Miss"].click()
        for _ in 0..<3 { app.typeKey(.delete, modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["Three misses in a row"].appears(within: 5))

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testSpacePlaysTheSongDuringASession() throws {
        // Arrange
        let app = launchToday()
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song A"].click()
        app.sheets.buttons["Done"].click()
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(app.buttons["Pause"].appears(within: 5))
    }

    @MainActor
    func testSpaceOnTodayTypesNowhere() throws {
        // Arrange
        let app = launchToday()

        // Act
        app.typeKey(" ", modifierFlags: [])

        // Assert: no field took the key
        XCTAssertEqual(app.textFields.count, 0)
    }

    @MainActor
    func testFocusPutsTheSidebarAwayAndBringsItBack() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("10 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.focusToggle.appears(within: 10))

        // Act: focus
        app.typeKey("f", modifierFlags: [.command, .shift])

        // Assert: Focus reads on, the sidebar is away and the step is large
        XCTAssertTrue(app.focusReads(on: true))
        XCTAssertFalse(app.outlines["Songs"].isHittable)

        // Act: leave focus
        app.focusToggle.click()

        // Assert: Focus reads off, and the sidebar is back
        XCTAssertTrue(app.outlines["Songs"].appears(within: 5))
        XCTAssertTrue(app.focusReads(on: false))
    }

    @MainActor
    func testFocusPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.focusToggle.appears(within: 10))
        app.focusToggle.click()
        XCTAssertTrue(app.focusReads(on: true))

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testPausingStopsTheSessionClockAndStepsMoveFromTheKeyboard() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("10 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Pause Session"].appears(within: 10))

        // Act: pause, then go to the next step
        app.buttons["Pause Session"].click()
        let paused = app.buttons["Resume Session"].appears(within: 5)
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert
        XCTAssertTrue(paused)
        XCTAssertTrue(app.staticTexts["Hear it first"].appears(within: 5))
    }

    @MainActor
    func testAPausedSessionCountsNoRepUntilItResumes() throws {
        // Arrange: five minutes, the cold run waiting
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        let clean = app.buttons["Clean"]
        XCTAssertTrue(clean.appears(within: 10))

        // Act: pause from the keyboard, then press Return
        app.typeKey("p", modifierFlags: [.command, .option])
        let banner = app.descendants(matching: .any)["Paused"].appears(within: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: said so, and the rep wasn't counted until Resume
        XCTAssertTrue(banner)
        XCTAssertFalse(clean.isEnabled)
        app.buttons["Resume"].click()
        XCTAssertTrue(clean.satisfies(NSPredicate(format: "isEnabled == true"), within: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testImStuckOffersHelpUntilItIsDismissed() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()

        // Act
        app.buttons["I'm Stuck"].click()
        let helped = app.staticTexts["Stuck"].appears(within: 5)
        app.buttons["Got It"].click()

        // Assert
        XCTAssertTrue(helped)
        XCTAssertTrue(app.buttons["I'm Stuck"].appears(within: 5))
    }

    @MainActor
    func testASuggestionTakenIsMarkedAsBeingTried() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        app.buttons["I'm Stuck"].click()

        // Act
        let tryIt = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Try: '")).firstMatch
        XCTAssertTrue(tryIt.appears(within: 5))
        tryIt.click()

        // Assert
        XCTAssertTrue(app.staticTexts["Trying It"].appears(within: 5))
    }

    @MainActor
    func testAStepThatRunsOverCountsBelowZero() throws {
        // Arrange: a planned minute lasts one second, so 5 minutes is 5 seconds
        let app = XCUIApplication()
        app.launchEnvironment["PRACTICEKIT_UI_TEST_MINUTE"] = "1"
        let launched = FixtureLibrary(songs: ["Song A"]).launch(app)
        XCTAssertTrue(
            launched.staticTexts["How long do you plan to practice?"].appears(within: 10))
        launched.chooseSong("Song A")
        choose("5 min", in: launched)

        // Act
        launched.toolbars.buttons["Start Session"].click()

        // Assert
        let over = launched.descendants(matching: .any)
            .matching(NSPredicate(format: "value ENDSWITH ' over'"))
        XCTAssertTrue(over.firstMatch.appears(within: 15))
    }

    @MainActor
    func testFocusIsInTheSessionBarToo() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Focus"].appears(within: 10))

        // Act
        bar.buttons["Focus"].click()

        // Assert: Focus is on, and the bar can leave it
        XCTAssertTrue(bar.buttons["Leave Focus"].appears(within: 5))
        XCTAssertTrue(app.focusReads(on: true))
    }
}
