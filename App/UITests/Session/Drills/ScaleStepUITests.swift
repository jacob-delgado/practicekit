import XCTest

/// The scale step's gate, and what comes after a scale passes: played
/// from memory on its check days, then reviewed in the weekly turn.
final class ScaleStepUITests: UITestCase {
    @MainActor
    func testTheCoachPassesTheScalesGatePartByPart() throws {
        // Arrange: the scale step, its first part at 80 BPM
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].appears(within: 5))
        let first = app.descendants(matching: .any)[
            "Now: Up and down, one note per click at 80 BPM. 5 clean in a row to go."]
        XCTAssertTrue(first.appears(within: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "scale"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()
        let path = app.descendants(matching: .any)["Your scale path: scale 1 of 16"]
        XCTAssertTrue(
            path.descendants(matching: .any)[
                "Learning now: A minor pentatonic, box 1, frets 5 to 8."
            ].exists)
        XCTAssertTrue(
            path.descendants(matching: .any)[
                "Next: E minor pentatonic, open position, frets 0 to 3."
            ]
            .exists)

        // Act: five clean runs
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }

        // Assert: the first part passed today; the next, and the click, at 60
        let second = app.descendants(matching: .any)[
            "Now: Up and down, two notes per click at 60 BPM. 5 clean in a row to go."]
        XCTAssertTrue(second.appears(within: 5))
        XCTAssertTrue(
            app.descendants(matching: .any)[
                "Passed today: Up and down, one note per click at 80 BPM."
            ].exists)
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Click: 60 BPM"].exists)

        // Act: five more for it, then five with eyes closed
        for _ in 0..<10 { app.typeKey(.return, modifierFlags: []) }

        // Assert
        let passed = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'You passed A minor pentatonic'"))
        XCTAssertTrue(passed.firstMatch.appears(within: 5))
    }

    @MainActor
    func testTheStepCanWorkOnAnotherScale() throws {
        // Arrange: the path's first scale
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].appears(within: 5))

        // Act: open from the Session menu, then cancel
        app.menuBars.menuBarItems["Session"].click()
        app.menuBars.menuItems["Choose Scale…"].click()

        // Assert: the sheet opens
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.appears(within: 5))
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(homes.firstMatch.disappears(within: 5))

        // Act: G major instead, from the step's button
        app.buttons["Choose Scale…"].click()
        XCTAssertTrue(homes.firstMatch.appears(within: 5))
        homes.radioButtons["G"].firstMatch.click()
        app.sheets.radioButtons.matching(NSPredicate(format: "label BEGINSWITH %@", "Major"))
            .firstMatch
            .click()
        app.sheets.buttons["Choose"].click()

        // Assert: the step works on it, and says so under its name
        XCTAssertTrue(app.staticTexts["G major"].appears(within: 5))
        XCTAssertFalse(app.staticTexts["A minor pentatonic"].exists)
        let detail = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "G major, position 1", "G major, position 1"))
        XCTAssertTrue(detail.firstMatch.exists)
    }

    @MainActor
    func testACleanRunUnderThePartsTempoHoldsTheCount() throws {
        // Arrange: the scale step, three clean at 80, then the click
        // slowed to 70
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].appears(within: 5))
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Click: 80 BPM"].appears(within: 5))
        bar.buttons["Click Slower"].click()
        bar.buttons["Click Slower"].click()
        XCTAssertTrue(bar.buttons["Click: 70 BPM"].appears(within: 5))

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert: said why it didn't count, and the three stand
        let held = "Clean at 70 BPM: under 80, so it doesn't count. Your 3 in a row stand."
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", held, held))
                .firstMatch.appears(within: 5))
        XCTAssertTrue(
            app.descendants(matching: .any)[
                "Now: Up and down, one note per click at 80 BPM. 3 clean in a row, 2 to go."
            ].exists)
    }

    /// Along the way, Edit › Undo I Know This One ends with the step's
    /// view: the only check of `ScaleView`'s glue into `UndoOffers`, whose
    /// rules `UndoOffersTests` pins. Left offered, it would call into the
    /// session's scale once the session had let it go.
    @MainActor
    func testIKnowThisOnePassesTheScaleAndCanBeUndone() throws {
        // Arrange: the scale step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        let know = app.buttons["I Know This One"]
        XCTAssertTrue(know.appears(within: 5))
        let passed = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'You passed A minor pentatonic'")
        ).firstMatch

        // Act: I know this one
        know.click()

        // Assert: passed, with Undo at hand
        XCTAssertTrue(passed.appears(within: 5))
        try app.auditAccessibility()

        // Act: Undo
        app.buttons["Undo"].click()

        // Assert: the gate as it was
        XCTAssertTrue(know.appears(within: 5))

        // Act: again, then Edit › Undo
        know.click()
        XCTAssertTrue(passed.appears(within: 5))
        app.typeKey("z", modifierFlags: .command)

        // Assert
        XCTAssertTrue(know.appears(within: 5))

        // Act: known again, then the session stopped and its summary closed
        know.click()
        XCTAssertTrue(passed.appears(within: 5), "known again")
        app.stopSession()
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10),
            "back on Today, the step gone")

        // Assert: nothing left to undo
        XCTAssertFalse(app.offersUndo(), "Undo I Know This One went with the step")
    }

    @MainActor
    func testAPassedScaleSaysWhenPassedScalesComeBack() throws {
        // Arrange: the scale step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        let know = app.buttons["I Know This One"]
        XCTAssertTrue(know.appears(within: 5))

        // Act
        know.click()

        // Assert: the next scale, and when this one comes back: from memory,
        // then in the weekly review
        let after = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@ AND value CONTAINS 'Next time: '",
                "You'll play A minor pentatonic (box 1) from memory in 1, 3, 7 and 21 days, then in the "
            ))
        XCTAssertTrue(after.firstMatch.appears(within: 5))
    }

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
        let title = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "A minor pentatonic", "A minor pentatonic"))
        XCTAssertTrue(title.firstMatch.appears(within: 5))
        XCTAssertTrue(app.buttons["I Know This One"].exists)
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

        // Assert: the scale played longest ago, from memory: no neck, or
        // the lines about it that would give it away, yet
        XCTAssertTrue(review.appears(within: 5))
        XCTAssertTrue(app.staticTexts["From memory: A minor pentatonic, box 1"].exists)
        XCTAssertTrue(app.buttons["Start the Minute"].exists)
        XCTAssertFalse(Self.fretboard(in: app).exists)
        let aboutIt = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Box 1, frets 5 to 8",
            "Box 1, frets 5 to 8")
        XCTAssertFalse(app.staticTexts.matching(aboutIt).firstMatch.exists)

        // Act: its first run clean
        app.typeKey(.return, modifierFlags: [])

        // Assert: said, and the neck back for the relaxed minute
        let clean = app.staticTexts.matching(
            NSPredicate(
                format: "value == %@",
                "Clean from memory: A minor pentatonic (box 1) stays passed."))
        XCTAssertTrue(clean.firstMatch.appears(within: 5))
        XCTAssertTrue(Self.fretboard(in: app).exists)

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

extension XCUIApplication {
    /// Whether Edit › Undo is offered, read with the menu open, as its
    /// items are checked as it opens.
    @MainActor
    fileprivate func offersUndo(file: StaticString = #filePath, line: UInt = #line) -> Bool {
        menuBars.menuBarItems["Edit"].click()
        let undo = menuItems["undo:"]
        XCTAssertTrue(undo.appears(within: 5), "Edit opens", file: file, line: line)
        let isOffered = undo.isEnabled
        typeKey(.escape, modifierFlags: [])
        return isOffered
    }
}
