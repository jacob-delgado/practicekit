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

        // Act
        choose("15 min", in: app)

        // Assert
        XCTAssertTrue(disabledAtFirst)
        XCTAssertTrue(start.isEnabled)
    }

    @MainActor
    func testAFiveMinuteSessionPassesAfterFiveCleanAndIsSaved() throws {
        // Arrange
        let app = launchToday()
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["It was clean"].waitForExistence(timeout: 10))

        // Act: cold run, five clean, finish and rate it
        app.buttons["It was clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        let passed = app.staticTexts["Passed: 5 clean in a row."].waitForExistence(timeout: 5)
        app.buttons["Finish"].click()
        app.sheets.buttons["Good: the session"].click()
        app.sheets.buttons["Done"].click()

        // Assert: passed, and today now counts as a practice day
        XCTAssertTrue(passed)
        XCTAssertTrue(app.staticTexts["1 of 5 practice days"].waitForExistence(timeout: 10))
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
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["It wasn't"].waitForExistence(timeout: 10))
        app.buttons["It wasn't"].click()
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
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        let clean = app.buttons["It was clean"]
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
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["It was clean"].waitForExistence(timeout: 10))
        app.buttons["It was clean"].click()

        // Act
        app.buttons["I'm stuck"].click()
        let helped = app.staticTexts["Stuck"].waitForExistence(timeout: 5)
        app.buttons["Got it"].click()

        // Assert
        XCTAssertTrue(helped)
        XCTAssertTrue(app.buttons["I'm stuck"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheWarmUpShowsTodaysExerciseAndPassesTheAudit() throws {
        // Arrange
        let app = launchToday()
        choose("15 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Pause Session"].waitForExistence(timeout: 10))

        // Act: tune, hear it first, then the warm-up
        app.typeKey(.rightArrow, modifierFlags: .command)
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert
        let note = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Not a speed test'"))
        XCTAssertTrue(note.firstMatch.waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "warm-up"
        add(screenshot)
        try app.auditAccessibility()
    }

    @MainActor
    func testTheScaleStepShowsTheFirstScaleAndItsGatePasses() throws {
        // Arrange
        let app = launchToday()
        choose("15 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Pause Session"].waitForExistence(timeout: 10))
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "scale"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()

        // Act: pass the three parts of the gate
        for label in [
            "Mark passed: Up and down, one note per click at 80 BPM",
            "Mark passed: Up and down, two notes per click at 60 BPM",
            "Mark passed: Once more with your eyes closed, relaxed and even",
        ] {
            app.buttons[label].click()
        }

        // Assert
        let passed = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'You passed A minor pentatonic'"))
        XCTAssertTrue(passed.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testChordChangesAreEnteredChosenAndDrilled() throws {
        // Arrange: a 15-minute session on Song A, at its chord changes step
        let app = launchToday()
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song A"].click()
        app.sheets.buttons["Done"].click()
        choose("15 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Pause Session"].waitForExistence(timeout: 10))
        for _ in 0..<5 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Add Chords…"].waitForExistence(timeout: 5))

        // Act: enter the chords
        app.buttons["Add Chords…"].click()
        app.popovers.textFields.firstMatch.click()
        app.typeText("G D Em C\r")

        // Assert
        XCTAssertTrue(app.staticTexts["Chords: G D Em C"].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "chord-shapes"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()

        // Act: drill G to D for a minute (two seconds under test)
        app.radioButtons["2. Practice Changes"].click()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'G to D'")).firstMatch.click()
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

    @MainActor
    func testASuggestionTakenIsMarkedAsBeingTried() throws {
        // Arrange
        let app = launchToday()
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["It was clean"].waitForExistence(timeout: 10))
        app.buttons["It was clean"].click()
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
