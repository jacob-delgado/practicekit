import XCTest

final class SessionUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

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
            "Clean: right notes, each clear (muted ones muted), no stray strings, in time, no stops."

        // Act: start
        app.toolbars.buttons["Start Session"].click()

        // Assert: said with the cold run, naming its miss
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["\(clean) Unsure? Choose It Wasn't."].exists)

        // Act: the cold run
        app.buttons["It Was Clean"].click()

        // Assert: said with the reps after it
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["\(clean) Unsure? Call it a miss."].exists)
    }

    @MainActor
    func testTheReviewIsOfTheSongPracticedLast() throws {
        // Arrange: a session on Song B, saved
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        app.startSession("5 min", song: "Song B")
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act: plan 15 minutes on Song A
        app.chooseSong("Song A")
        choose("15 min", in: app)

        // Assert: the plan's review names Song B, its tile read as text
        let review = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Review, ' AND value ENDSWITH ', Song B'"))
        XCTAssertTrue(review.firstMatch.waitForExistence(timeout: 5))

        // Act: start, and on to the review
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].waitForExistence(timeout: 10))
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }

        // Assert: the review step shows Song B's player, to play it through
        let step = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Step 4 of 5: Review'"))
        XCTAssertTrue(step.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testAFiveMinuteSessionPassesAfterFiveCleanAndIsSaved() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))

        // Act: cold run, five clean, finish and rate it
        app.buttons["It Was Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        let passed = app.staticTexts["Passed: 5 clean in a row."].waitForExistence(timeout: 5)
        app.finishSession()
        let faces = ["Rough", "OK", "Good"].filter {
            app.sheets.buttons["\($0): the session"].exists
        }
        app.sheets.buttons["Good: the session"].click()
        app.sheets.buttons["Done"].click()

        // Assert: passed, rated by how it went, and today now counts as a
        // practice day
        XCTAssertTrue(passed)
        XCTAssertEqual(faces, ["Rough", "OK", "Good"])
        XCTAssertTrue(app.staticTexts["1 of 5 practice days"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testALaterSittingAsksForItsFirstRunNotTheColdRun() throws {
        // Arrange: a first sitting on Song A, its cold run played
        let app = launchToday()
        app.startSession()
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        app.stopSession()
        let firstNamesTheColdRun = app.sheets.staticTexts["Cold run"].exists
        app.sheets.buttons["Done"].click()

        // Act: a second sitting on the same song, its first run played
        app.startSession()
        let asked = app.staticTexts[
            "First run: play it once, straight through. Today's cold run came earlier; this one counts toward 5 clean in a row."
        ]
        .waitForExistence(timeout: 10)
        app.buttons["It Was Clean"].click()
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
        XCTAssertTrue(app.buttons["It Wasn't"].waitForExistence(timeout: 10))
        app.buttons["It Wasn't"].click()
        for _ in 0..<3 { app.typeKey(.delete, modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["Three misses in a row"].waitForExistence(timeout: 5))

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
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))

        // Act
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.toolbars.buttons["Focus"].waitForExistence(timeout: 10))

        // Act: focus
        app.typeKey("f", modifierFlags: [.command, .shift])

        // Assert: the sidebar is away and the step is large
        XCTAssertTrue(app.toolbars.buttons["Leave Focus"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.outlines["Songs"].isHittable)

        // Act: leave focus
        app.toolbars.buttons["Leave Focus"].click()

        // Assert: the sidebar is back
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.toolbars.buttons["Focus"].exists)
    }

    @MainActor
    func testFocusPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.toolbars.buttons["Focus"].waitForExistence(timeout: 10))
        app.toolbars.buttons["Focus"].click()
        XCTAssertTrue(app.toolbars.buttons["Leave Focus"].waitForExistence(timeout: 5))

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
        XCTAssertTrue(app.buttons["Pause Session"].waitForExistence(timeout: 10))

        // Act: pause, then go to the next step
        app.buttons["Pause Session"].click()
        let paused = app.buttons["Resume Session"].waitForExistence(timeout: 5)
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert
        XCTAssertTrue(paused)
        XCTAssertTrue(app.staticTexts["Hear it first"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAPausedSessionCountsNoRepUntilItResumes() throws {
        // Arrange: five minutes, the cold run waiting
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        let clean = app.buttons["It Was Clean"]
        XCTAssertTrue(clean.waitForExistence(timeout: 10))

        // Act: pause from the keyboard, then press Return
        app.typeKey("p", modifierFlags: [.command, .option])
        let banner = app.descendants(matching: .any)["Paused"].waitForExistence(timeout: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: said so, and the rep wasn't counted until Resume
        XCTAssertTrue(banner)
        XCTAssertFalse(clean.isEnabled)
        app.buttons["Resume"].click()
        let enabled = expectation(
            for: NSPredicate(format: "isEnabled == true"), evaluatedWith: clean)
        wait(for: [enabled], timeout: 5)
        try app.auditAccessibility()
    }

    @MainActor
    func testImStuckOffersHelpUntilItIsDismissed() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()

        // Act
        app.buttons["I'm stuck"].click()
        let helped = app.staticTexts["Stuck"].waitForExistence(timeout: 5)
        app.buttons["Got it"].click()

        // Assert
        XCTAssertTrue(helped)
        XCTAssertTrue(app.buttons["I'm stuck"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testASuggestionTakenIsMarkedAsBeingTried() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        app.buttons["I'm stuck"].click()

        // Act
        let tryIt = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Try: '")).firstMatch
        XCTAssertTrue(tryIt.waitForExistence(timeout: 5))
        tryIt.click()

        // Assert
        XCTAssertTrue(app.staticTexts["Trying It"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAStepThatRunsOverCountsBelowZero() throws {
        // Arrange: a planned minute lasts one second, so 5 minutes is 5 seconds
        let app = XCUIApplication()
        app.launchEnvironment["PRACTICEKIT_UI_TEST_MINUTE"] = "1"
        let launched = FixtureLibrary(songs: ["Song A"]).launch(app)
        XCTAssertTrue(
            launched.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        launched.chooseSong("Song A")
        choose("5 min", in: launched)

        // Act
        launched.toolbars.buttons["Start Session"].click()

        // Assert
        let over = launched.descendants(matching: .any)
            .matching(NSPredicate(format: "value ENDSWITH ' over'"))
        XCTAssertTrue(over.firstMatch.waitForExistence(timeout: 15))
    }

    @MainActor
    func testFocusIsInTheSessionBarToo() throws {
        // Arrange
        let app = launchToday()
        app.chooseSong("Song A")
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Focus"].waitForExistence(timeout: 10))

        // Act
        bar.buttons["Focus"].click()

        // Assert: Focus is on, and the bar can leave it
        XCTAssertTrue(bar.buttons["Leave Focus"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.toolbars.buttons["Leave Focus"].exists)
    }
}
