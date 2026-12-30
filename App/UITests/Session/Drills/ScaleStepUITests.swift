import XCTest

/// The scale step's gate, passed part by part or marked known, what it
/// says of when a passed scale comes back (`ScaleReviewUITests`), and its
/// tempo, the exercise: between − and + in CI's window, in the smallest
/// carried by the click's button, and changed from the keyboard in both.
final class ScaleStepUITests: UITestCase {
    /// The click in `bar` saying `words`: its tempo, or where the bar has
    /// no room for that, its button, which says the tempo in its place.
    @MainActor
    private func click(in bar: XCUIElement, saying words: String) -> XCUIElement {
        bar.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@", words, words)
        ).firstMatch
    }

    @MainActor
    func testTheCoachPassesTheScalesGatePartByPart() throws {
        // Arrange: the scale step, its first part at 80 BPM, in a window
        // whose bar has room for the click's tempo beside − and +
        let app = FixtureLibrary(songs: ["Song A"], screen: FixtureLibrary.screenAsWideAsCIs)
            .launch()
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

        // Assert: the first part passed today; the next, the click, and
        // the display's BPM, with no song open, at 60
        let second = app.descendants(matching: .any)[
            "Now: Up and down, two notes per click at 60 BPM. 5 clean in a row to go."]
        XCTAssertTrue(second.appears(within: 5))
        XCTAssertTrue(
            app.descendants(matching: .any)[
                "Passed today: Up and down, one note per click at 80 BPM."
            ].exists)
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(click(in: bar, saying: "Click: 60 BPM").exists, "the click at the part's 60")
        let displayAt60 = "(?s)Step .*\\b60,? BPM.*"
        XCTAssertTrue(
            bar.descendants(matching: .any).matching(
                NSPredicate(
                    format: "label MATCHES %@ OR value MATCHES %@", displayAt60, displayAt60)
            ).firstMatch.appears(within: 5),
            "the display's BPM, with no song open, the click's 60")

        // Act: five more for it, then five with eyes closed
        for _ in 0..<10 { app.typeKey(.return, modifierFlags: []) }

        // Assert
        let passed = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'You passed A minor pentatonic'"))
        XCTAssertTrue(passed.firstMatch.appears(within: 5))
    }

    /// Edit's Undo and Redo of I Know This One go with the scale they
    /// were for: on another they would do nothing.
    @MainActor
    func testAnotherScaleChosenTakesIKnowThisOnesRedoAway() throws {
        // Arrange: A minor pentatonic marked known, then Edit › Undo
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        let know = app.buttons["I Know This One"]
        XCTAssertTrue(know.appears(within: 5))
        know.click()
        XCTAssertTrue(app.buttons["Undo"].appears(within: 5), "known")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(know.appears(within: 5), "undone")
        XCTAssertTrue(app.isEditItemEnabled("redo:"), "Redo offered")

        // Act: G major instead
        app.buttons["Choose Scale…"].click()
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.appears(within: 5))
        homes.radioButtons["G"].firstMatch.click()
        app.chooseType("Major")
        app.sheets.buttons["Choose"].click()
        XCTAssertTrue(app.staticTexts["G major"].appears(within: 5))

        // Assert: neither offered for G major
        XCTAssertFalse(app.isEditItemEnabled("redo:"), "no Redo for another scale")
        XCTAssertFalse(app.isEditItemEnabled("undo:"), "no Undo for another scale")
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

    /// Along the way, in CI's window the step's tempo sits between − and
    /// +, and + says the tempo it leaves, as VoiceOver hears it change.
    @MainActor
    func testACleanRunUnderThePartsTempoHoldsTheCount() throws {
        // Arrange: the scale step, three clean at 80, then the click
        // slowed to 70: the bar's + once, beside the tempo, then
        // Playback's Click Slower (⌃⌘↓), which changes it whatever room
        // the bar leaves it, three times
        let app = FixtureLibrary(songs: ["Song A"], screen: FixtureLibrary.screenAsWideAsCIs)
            .launch()
        app.startSession(song: nil, drills: ["Scale"])
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].appears(within: 5))
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }
        let bar = app.groups["PlayerBar"]
        let tempo = click(in: bar, saying: "Click: 80 BPM")
        XCTAssertTrue(tempo.appears(within: 5), "the click at 80")
        let slower = bar.buttons["Click Slower"]
        let faster = bar.buttons["Click Faster"]
        XCTAssertTrue(
            slower.exists && faster.exists
                && slower.frame.maxX <= tempo.frame.minX && tempo.frame.maxX <= faster.frame.minX,
            "in CI's window, the step's tempo between − and +")
        faster.click()
        XCTAssertTrue(
            faster.satisfies(within: 5) { $0.value as? String == "85 BPM" },
            "Click Faster says the tempo it left")
        XCTAssertTrue(click(in: bar, saying: "Click: 85 BPM").exists, "the click at 85")
        for _ in 0..<3 { app.typeKey(.downArrow, modifierFlags: [.command, .control]) }
        XCTAssertTrue(
            click(in: bar, saying: "Click: 70 BPM").appears(within: 5), "⌃⌘↓ is Click Slower")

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

    /// Along the way, Edit › Undo I Know This One has its Redo, and ends
    /// with the step's view: the only check of `ScaleView`'s glue into
    /// `UndoOffers`, whose rules `UndoOffersTests` pins. Left offered, it
    /// would call into the session's scale once the session had let it
    /// go. It is offered only while the step takes a change: neither
    /// paused nor under the session's summary.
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

        // Act: Edit › Redo, then the session paused
        app.typeKey("z", modifierFlags: [.command, .shift])
        XCTAssertTrue(passed.appears(within: 5), "Redo marks it known again")
        app.typeKey("p", modifierFlags: [.command, .option])
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Resume Session"].appears(within: 5), "paused")

        // Assert: nothing to undo while the step holds
        XCTAssertFalse(app.isEditItemEnabled("undo:"), "paused, the step takes no change")

        // Act: resumed
        app.typeKey("p", modifierFlags: [.command, .option])
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Pause Session"].appears(within: 5), "resumed")

        // Assert: offered again, as the step's Undo is
        XCTAssertTrue(app.isEditItemEnabled("undo:"), "Undo I Know This One is back")

        // Act: the session stopped
        app.stopSession()
        XCTAssertTrue(app.sheets.buttons["Done"].appears(within: 10), "the summary shows")

        // Assert: nothing to undo under the summary
        XCTAssertFalse(app.isEditItemEnabled("undo:"), "the summary has counted the scale")

        // Act: the summary closed
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10),
            "back on Today, the step gone")

        // Assert: nothing left to undo
        XCTAssertFalse(app.isEditItemEnabled("undo:"), "Undo I Know This One went with the step")
    }

    /// An Undo of I Know This One that couldn't be saved says so, and the
    /// Undo that then works takes the words back with the scale.
    @MainActor
    func testAnUndoThatWorksAfterOneThatFailedTakesItsWordsBack() throws {
        // Arrange: the scale marked known, its first Undo to be refused
        let app = XCUIApplication()
        app.launchEnvironment["PRACTICEKIT_UI_TEST_SCALE_UNDO"] = "refused-once"
        _ = FixtureLibrary(songs: ["Song A"]).launch(app)
        app.startSession(song: nil, drills: ["Scale"])
        let know = app.buttons["I Know This One"]
        XCTAssertTrue(know.appears(within: 5))
        know.click()
        let passed = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'You passed A minor pentatonic'")
        ).firstMatch
        XCTAssertTrue(passed.appears(within: 5), "marked known")
        let words = "That could not be undone. Try again."
        let couldNot = app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch

        // Act: Undo, refused
        app.buttons["Undo"].click()

        // Assert: said, the scale still passed
        XCTAssertTrue(couldNot.appears(within: 5), "the step says the Undo failed")
        XCTAssertTrue(passed.exists, "still passed")

        // Act: Undo again
        app.buttons["Undo"].click()

        // Assert: the gate back, and the words gone with the failure
        XCTAssertTrue(know.appears(within: 5), "undone")
        XCTAssertTrue(couldNot.disappears(within: 5), "the failure is no longer said")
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

    /// In the smallest window, a step with a tempo of its own has the
    /// click's button in place of − and +, on every step alike: the
    /// button onward, as wide on the last step as Finish, and the step's
    /// clock, laid out as past its time, leave no room for them. The
    /// button says the step's tempo to VoiceOver and in its help tag, on
    /// and off, and Playback's Click Faster (⌃⌘↑) changes it.
    @MainActor
    func testInTheSmallestWindowTheClicksButtonCarriesTheStepsTempo() throws {
        // Arrange: a step that starts the click, the scale before the
        // changes, in the smallest window, its length chosen before the
        // changes' sheet covers it
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10), "Today")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        for drill in ["Scale", "Chord changes"] { app.chooseDrill(drill) }
        let choose = app.sheets.buttons["Choose"]
        XCTAssertTrue(choose.appears(within: 5), "the changes, with no song to take them from")
        choose.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(bar.buttons["Stop Session"].appears(within: 10), "the session, Tune first")
        app.typeKey(.rightArrow, modifierFlags: .command)
        let stop = bar.buttons["Stop the Click"]
        XCTAssertTrue(stop.appears(within: 5), "the step starts its click")
        XCTAssertTrue(
            (stop.value as? String)?.contains("Click: 80 BPM") == true,
            "the button says the step's tempo")
        XCTAssertFalse(bar.buttons["Click Slower"].exists, "no − beside it")

        // Act
        stop.click()

        // Assert: off, and the button says the step's tempo
        let start = bar.buttons["Start the Click"]
        XCTAssertTrue(start.appears(within: 5), "stopped")
        XCTAssertEqual(
            start.value as? String, "Click off: this step plays at 80 BPM",
            "the button says the step's tempo")
        XCTAssertTrue(bar.buttons["Next Step"].exists, "the session's controls beside it")

        // Act: on again
        app.typeKey("k", modifierFlags: .command)

        // Assert: on
        XCTAssertTrue(stop.appears(within: 5), "⌘K starts it")

        // Act: faster
        app.typeKey(.upArrow, modifierFlags: [.command, .control])

        // Assert: the button says the tempo it went to
        XCTAssertTrue(
            stop.satisfies(within: 5) { ($0.value as? String)?.contains("Click: 85 BPM") == true },
            "⌃⌘↑ is Click Faster, and the button says the new tempo")
    }
}
