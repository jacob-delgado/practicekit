import XCTest

/// What comes after a scale passes: played from memory on its check days,
/// learned again when missed, then reviewed a minute at a time in the
/// weekly turn.
final class ScaleReviewUITests: UITestCase {
    @MainActor
    func testAScalePassedYesterdayIsPlayedFromMemoryFirst() throws {
        // Arrange: the path's first scale passed yesterday
        var library = FixtureLibrary(songs: ["Song A"])
        library.scalesPassed = .firstYesterday
        let app = library.launch()

        // Act
        app.startSession(song: nil, drills: ["Scale"])

        // Assert: named, with no neck to read it from, and Clean as a run
        // from memory means it, not as a song's run does
        let check = app.staticTexts["From memory: A minor pentatonic, box 1"]
        XCTAssertTrue(check.appears(within: 5))
        XCTAssertFalse(Self.fretboard(in: app).exists)
        XCTAssertTrue(Self.text(containing: "one slipped note still counts", in: app).exists)
        XCTAssertFalse(Self.text(containing: "no stray strings", in: app).exists)
        try app.auditAccessibility()

        // Act: played clean
        app.typeKey(.return, modifierFlags: [])

        // Assert: said, then the path's next scale, its gate not counted
        let clean = app.staticTexts.matching(
            NSPredicate(
                format: "value == %@",
                "Clean from memory: A minor pentatonic (box 1) stays passed."))
        XCTAssertTrue(clean.firstMatch.appears(within: 5))
        XCTAssertTrue(app.staticTexts["E minor pentatonic"].exists)
        XCTAssertTrue(
            app.descendants(matching: .any)[
                "Now: Up and down, one note per click at 80 BPM. 5 clean in a row to go."
            ].exists)
        // Assert: its how-to names the box passed yesterday as its shape,
        // moved down to the nut
        let yourBox = app.staticTexts.matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH %@ AND label ENDSWITH %@) OR (value BEGINSWITH %@ AND value ENDSWITH %@)",
                "Same shape as your A minor pentatonic (box 1), passed ",
                "; home is now E (orange), not A.",
                "Same shape as your A minor pentatonic (box 1), passed ",
                "; home is now E (orange), not A."))
        XCTAssertTrue(yourBox.firstMatch.exists)
    }

    /// Text that says `words`, whether macOS reads it as a label or a
    /// value.
    @MainActor
    private static func text(containing words: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)
        ).firstMatch
    }

    /// Asserts the step awaits A minor pentatonic's run from memory, its
    /// minute not yet started: no neck yet, nor the lines about the scale
    /// that would give it away, and help for a tense hand alone, as one
    /// run judged on its own has no next try to be stuck on.
    @MainActor
    private static func assertAwaitsItsRunFromMemory(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            app.staticTexts["From memory: A minor pentatonic, box 1"].exists, file: file,
            line: line)
        XCTAssertTrue(app.buttons["Start the Minute"].exists, file: file, line: line)
        XCTAssertFalse(fretboard(in: app).exists, "no neck", file: file, line: line)
        let aboutIt = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Box 1, frets 5 to 8",
            "Box 1, frets 5 to 8")
        XCTAssertFalse(
            app.staticTexts.matching(aboutIt).firstMatch.exists, "nothing about its notes",
            file: file, line: line)
        XCTAssertTrue(
            app.buttons["Feeling Tense"].exists, "help for a tense hand", file: file, line: line)
        XCTAssertFalse(
            app.buttons["I'm Stuck"].exists, "no I'm Stuck from memory", file: file, line: line)
    }

    /// The scale step's neck, wherever it shows.
    @MainActor
    private static func fretboard(in app: XCUIApplication) -> XCUIElement {
        app.images.matching(NSPredicate(format: "label BEGINSWITH 'Fretboard:'")).firstMatch
    }

    @MainActor
    func testAScaleMissedTwiceFromMemoryIsLearnedAgainFirst() throws {
        // Arrange: the path's first scale missed from memory once already
        var library = FixtureLibrary(songs: ["Song A"])
        library.scalesPassed = .firstMissedOnce
        let app = library.launch()

        // Act: the step opens
        app.startSession(song: nil, drills: ["Scale"])

        // Assert: from memory, told first what one more miss does
        XCTAssertTrue(
            app.staticTexts["From memory: A minor pentatonic, box 1"].appears(within: 5))
        XCTAssertTrue(Self.text(containing: "miss it again and it goes back", in: app).exists)

        // Act: missed again
        app.typeKey(.delete, modifierFlags: [])

        // Assert: its gate again, ahead of the next scale on the path
        XCTAssertTrue(
            app.staticTexts["A minor pentatonic"].appears(within: 5), "learned again: its title")
        XCTAssertTrue(app.buttons["I Know This One"].exists, "its gate again")
    }

    @MainActor
    func testAPausedSessionHoldsTheScaleReviewsMinute() throws {
        // Arrange: a passed scale's review ready to start
        var library = FixtureLibrary(songs: ["Song A"])
        library.scalesPassed = .everyOne
        let app = library.launch()
        app.startSession(song: nil, drills: ["Scale"])
        let start = app.buttons["Start the Minute"]
        let reviewNow = app.buttons["Review Now"]
        if firstToAppear(reviewNow, or: start, within: 5) === reviewNow { reviewNow.click() }
        XCTAssertTrue(start.appears(within: 5))

        // Act: started, then paused while the click counts in
        start.click()
        let started = ContinuousClock.now
        XCTAssertTrue(
            app.staticTexts["Counting in: start on the beat after the count."].appears(within: 5))
        app.groups["PlayerBar"].buttons["Pause Session"].click()

        // Assert: held, not run out while paused (2 seconds under test,
        // after a count-in of 3), and it can't start until the session
        // goes on
        let over = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Time.' OR value BEGINSWITH 'Time.'"))
        // Its 3-second count-in and 2-second minute, and three seconds a
        // loaded runner can end them late by
        XCTAssertTrue(over.firstMatch.staysAway(for: 3 + 2 + 3, since: started))
        XCTAssertTrue(start.exists)
        XCTAssertFalse(start.isEnabled)
    }

    /// Also the only check that the review's minute after its run from
    /// memory is free play (`SessionModel.coachStage` reading
    /// `ScaleModel.coachAwaits`), whose rule
    /// `CoachStageTests.aScalePlayedFreelyAfterItsRunFromMemoryTakesNoRuns`
    /// pins: no marks, no count in the bar, and Return takes no run; that
    /// its line, on the session's last step, ends with Finish
    /// (`CoachView.freePlayLine`); and that the coach offers Feeling Tense
    /// alone from the run from memory on
    /// (`CoachStageTests.helpIsOfferedForWhatThereIsToHelpWith`).
    @MainActor
    func testWithEveryScalePassedTheStepOffersOneToReview() throws {
        // Arrange: every scale on the path passed, and a minute of ten
        // seconds: long enough that a slow runner's Stop lands inside it,
        // short enough to wait out
        var library = FixtureLibrary(songs: ["Song A"])
        library.scalesPassed = .everyOne
        let app = XCUIApplication()
        app.launchEnvironment["PRACTICEKIT_UI_TEST_DRILL_MINUTE"] = "10"
        _ = library.launch(app)
        let review = app.staticTexts["Review: once from memory, then a relaxed minute"]

        // Act
        app.startSession(song: nil, drills: ["Scale"])

        // Assert: said, with what to do next
        let done = app.staticTexts["Every scale on the path is passed."]
        if firstToAppear(done, or: review, within: 5) === review {
            throw XCTSkip("Today is the review day, which brings a passed scale back by itself.")
        }
        XCTAssertTrue(done.exists)
        let next = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH %@", "To play one now, review A minor pentatonic")
        )
        XCTAssertTrue(next.firstMatch.exists)
        try app.auditAccessibility()

        // Act: review it now
        app.buttons["Review Now"].click()

        // Assert: the scale played longest ago, from memory
        XCTAssertTrue(review.appears(within: 5))
        Self.assertAwaitsItsRunFromMemory(in: app)

        // Act: its first run clean
        app.typeKey(.return, modifierFlags: [])

        // Assert: said, and the neck back for the relaxed minute
        let clean = Self.text(
            containing: "Clean from memory: A minor pentatonic (box 1) stays passed.", in: app)
        XCTAssertTrue(clean.appears(within: 5))
        XCTAssertTrue(Self.fretboard(in: app).exists)
        // Assert: played freely, no run to mark, and help only for a
        // tense hand, as there's no run to be stuck on
        let freePlay = Self.text(containing: "No runs to mark.", in: app)
        let barCount = ColdRunUITests.barStep(saying: "in a row", in: app)
        XCTAssertTrue(freePlay.appears(within: 5), "the coach's free play")
        // Its one step is the last, so the line ends with Finish, not a
        // dimmed Next Step (its "Finish and Save" has no-break spaces)
        XCTAssertTrue(
            Self.text(containing: "finish with Finish", in: app).exists, "the last step's way on")
        XCTAssertFalse(app.buttons["Clean"].exists, "no marks")
        XCTAssertFalse(barCount.exists, "no count in the bar")
        XCTAssertTrue(
            app.buttons["Feeling Tense"].exists && !app.buttons["I'm Stuck"].exists,
            "Feeling Tense alone: no run to be stuck on")

        // Act: Return in the free play
        app.typeKey(.return, modifierFlags: [])

        // Assert: no run taken, the count still not shown
        XCTAssertTrue(freePlay.stays(for: 1), "still free play")
        XCTAssertFalse(barCount.exists, "no count after Return")

        // Act: the minute, counted in, then stopped
        app.buttons["Start the Minute"].click()
        let stop = app.buttons["Stop the Minute"]
        XCTAssertTrue(stop.appears(within: 5))
        stop.click()

        // Assert: stopped with nothing counted, to start again
        XCTAssertTrue(app.buttons["Start the Minute"].appears(within: 5))

        // Act: the minute again
        app.buttons["Start the Minute"].click()

        // Assert: reviewed once it is up, with nothing to count
        let reviewed = app.staticTexts.matching(NSPredicate(format: "value == 'Reviewed.'"))
        XCTAssertTrue(reviewed.firstMatch.appears(within: 30))
    }
}
