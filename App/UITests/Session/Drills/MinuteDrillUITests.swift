import XCTest

/// The one-minute changes drill (docs/design.md, *Guided step views*):
/// counted in with the click, so the first change isn't lost; stopped or
/// started over while it runs; its count stepped or typed.
final class MinuteDrillUITests: UITestCase {
    /// A five-minute session on A to D, chosen without a song, at its
    /// drill, with the click at `clickBPM`, or 100: at 30 BPM a one-bar
    /// count-in lasts 8 seconds, long enough to act in. A minute lasts 2
    /// seconds under UI test, or `minuteSeconds`, long enough to act in.
    /// The drills `before` it, chosen too, come first, and are stepped
    /// past.
    @MainActor
    private func drillAToD(
        clickBPM: Int? = nil, minuteSeconds: Int? = nil, after before: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        if let minuteSeconds {
            app.launchEnvironment["PRACTICEKIT_UI_TEST_DRILL_MINUTE"] = "\(minuteSeconds)"
        }
        _ = FixtureLibrary(songs: ["Song A"], screen: "1600x1000", clickBPM: clickBPM).launch(app)
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Click off: \(clickBPM ?? 100) BPM"].appears(within: 5),
            "the click starts at \(clickBPM ?? 100) BPM")
        app.chooseDrill("Chord changes")
        let from = app.sheets.radioGroups.matching(identifier: "From").firstMatch
        XCTAssertTrue(from.appears(within: 5))
        from.radioButtons["A"].click()
        app.sheets.radioGroups.matching(identifier: "To").firstMatch.radioButtons["D"].click()
        app.sheets.buttons["Choose"].click()
        for drill in before { app.chooseDrill(drill) }
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10), "the session")
        for _ in before { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.staticTexts["A to D"].appears(within: 10))
        app.radioButtons["2. Practice Changes"].click()
        return app
    }

    private static let countingIn = "Counting in: start after the count."
    private static let countInBeat = "Counting in, beat [1-4] of 4"
    private static let howTo =
        "Strum once on each chord: A to D is one, back to A is two. Not in time: as fast as it stays clean. The click only counts you in."
    private static let cleanMeans =
        "Clean: every string of the new chord rings (those marked × stay silent)."
    private static let howMany = "Time's up. How many clean changes?"

    @MainActor
    func testTheMinuteIsCountedInWithTheBarsBeats() throws {
        // Arrange
        let app = drillAToD(clickBPM: 30)

        // Act
        app.buttons["Start the Minute"].click()

        // Assert: counted in, each beat said with the bar's ("1 of 4"), and
        // Restart waiting for there to be something to restart
        XCTAssertTrue(app.staticTexts[Self.countingIn].appears(within: 5))
        let beat = app.staticTexts.matching(
            NSPredicate(
                format: "label MATCHES %@ OR value MATCHES %@", Self.countInBeat, Self.countInBeat))
        XCTAssertTrue(beat.firstMatch.exists)
        XCTAssertFalse(app.buttons["Restart the Minute"].isEnabled)
        try app.auditAccessibility()
    }

    @MainActor
    func testTheMinuteStoppedWhileCountedInAsksNoCount() throws {
        // Arrange: counting in, which an audit could outlast
        let app = drillAToD(clickBPM: 30)
        app.buttons["Start the Minute"].click()
        let started = ContinuousClock.now
        XCTAssertTrue(app.staticTexts[Self.countingIn].appears(within: 5))

        // Act
        app.buttons["Stop the Minute"].click()

        // Assert: ready again, and no count asked once the minute would
        // have ended
        XCTAssertTrue(app.buttons["Start the Minute"].appears(within: 5))
        // Its 8-second count-in and 2-second minute, and three seconds a
        // loaded runner can end them late by
        XCTAssertTrue(app.staticTexts[Self.howMany].staysAway(for: 8 + 2 + 3, since: started))
    }

    @MainActor
    func testRestartStartsTheMinuteOverCountedIn() throws {
        // Arrange: a second or two into a 6-second minute, after its
        // 8-second count-in at 30 BPM, leaving a slow runner time to click
        let app = drillAToD(clickBPM: 30, minuteSeconds: 6)
        app.buttons["Start the Minute"].click()
        let restart = app.buttons["Restart the Minute"]
        XCTAssertTrue(restart.appears(within: 5))
        XCTAssertTrue(restart.satisfies(within: 15) { $0.isEnabled })
        let firstBegan = ContinuousClock.now
        sleep(1)

        // Act
        restart.click()

        // Assert: counted in again for 8 seconds, so not over when the
        // first would have been, 4 or 5 seconds on; over after the new
        // minute
        XCTAssertTrue(app.staticTexts[Self.countingIn].appears(within: 5))
        // The first 6-second minute, begun as Restart could restart it, and
        // three seconds a loaded runner can end it late by
        XCTAssertTrue(app.staticTexts[Self.howMany].staysAway(for: 6 + 3, since: firstBegan))
        XCTAssertTrue(app.staticTexts[Self.howMany].appears(within: 20))
    }

    /// Along the way, after a scale step, ⌘← while the count types is
    /// the field's, moving its caret, not Session › Previous Step's,
    /// which dims while a field types (`TextFieldTyping`), so the step
    /// stays.
    @MainActor
    func testTheCleanChangesCanBeTyped() throws {
        // Arrange: a minute over, after a scale step
        let app = drillAToD(after: ["Scale"])
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(app.staticTexts[Self.howMany].appears(within: 10))
        let count = app.buttons["Clean changes"]
        // The display, read whole, starting with its title, its clock after.
        let display = { (start: String) in
            app.groups["PlayerBar"].staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
            ).firstMatch
        }
        let anyStep = display("Step ")
        XCTAssertTrue(anyStep.appears(within: 5), "the step's title in the bar")
        let read = anyStep.label.hasPrefix("Step ") ? anyStep.label : anyStep.value as? String
        let onTheDrill = display(String((read ?? "").prefix { $0 != ":" }) + ":")

        // Act: click the count, type 23
        count.click()
        let field = app.textFields["Clean changes"]
        let opened = field.appears(within: 5)
        try app.auditAccessibility()
        app.typeKey("a", modifierFlags: .command)
        app.typeText("23")

        // Act: ⌘← as it types
        app.typeKey(.leftArrow, modifierFlags: .command)

        // Assert: the field's, the step where it was, Previous Step dimmed
        XCTAssertTrue(onTheDrill.stays(for: 2), "⌘← in the count left the step where it was")
        XCTAssertEqual(
            app.enabledItems(in: "Session", of: ["Previous Step", "Next Step"]), [],
            "Previous Step and Next Step dimmed while the count types")

        // Act: Return
        app.typeKey(.return, modifierFlags: [])

        // Assert: a field only once clicked; the count is what was typed
        XCTAssertTrue(opened, "the count a field once clicked")
        XCTAssertTrue(count.appears(within: 5), "Return sets the count")
        XCTAssertEqual(count.value as? String, "23", "the count is what was typed")

        // Act
        app.buttons["Save"].click()

        // Assert
        let saved = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Saved: 23 clean changes.'"))
        XCTAssertTrue(saved.firstMatch.appears(within: 5))
    }

    @MainActor
    func testADigitPressedOpensTheCountWithIt() throws {
        // Arrange: a minute over, nothing clicked
        let app = drillAToD()
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(app.staticTexts[Self.howMany].appears(within: 10))
        let count = app.buttons["Clean changes"]

        // Act: 2 and 3 open the field with them typed
        app.typeKey("2", modifierFlags: [])
        app.typeKey("3", modifierFlags: [])
        let field = app.textFields["Clean changes"]
        let opened = field.appears(within: 5)
        XCTAssertTrue(field.satisfies(within: 5) { $0.value as? String == "23" })

        // Act: 4 types after them, and Return sets the count
        app.typeKey("4", modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(opened)
        XCTAssertTrue(count.appears(within: 5))
        XCTAssertEqual(count.value as? String, "234")
    }

    @MainActor
    func testADigitTypedOverTheOneThatOpenedTheCountReplacesIt() throws {
        // Arrange: 3 opened the count's field, which now has the keyboard
        let app = drillAToD()
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(app.staticTexts[Self.howMany].appears(within: 10))
        app.typeKey("3", modifierFlags: [])
        let field = app.textFields["Clean changes"]
        XCTAssertTrue(field.appears(within: 5))
        XCTAssertTrue(field.satisfies(within: 5) { $0.hasKeyboardFocus })

        // Act: the 3 selected and typed over with 4, then Return
        app.typeKey("a", modifierFlags: .command)
        app.typeKey("4", modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])

        // Assert: 4 replaced the 3 rather than typing after it
        let count = app.buttons["Clean changes"]
        XCTAssertTrue(count.appears(within: 5))
        XCTAssertEqual(count.value as? String, "4")
    }

    @MainActor
    func testAReturnTypedWithTheDigitsSetsTheCount() throws {
        // Arrange: a minute over, nothing clicked
        let app = drillAToD()
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(app.staticTexts[Self.howMany].appears(within: 10))

        // Act: 2, 3 and Return at once, before the field they open has the
        // keyboard
        app.typeText("23\r")

        // Assert: the count is set, and the Return wasn't the session's Clean
        let count = app.buttons["Clean changes"]
        XCTAssertTrue(count.appears(within: 5))
        XCTAssertEqual(count.value as? String, "23")
        let noneClean = "5 clean in a row to go"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", noneClean, noneClean)
            ).firstMatch.exists)
    }

    @MainActor
    func testSteppingTheCountWhileItIsTypedLeavesTheTyping() throws {
        // Arrange: a minute over, 23 typed in the count's field
        let app = drillAToD()
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(app.staticTexts[Self.howMany].appears(within: 10))
        app.buttons["Clean changes"].click()
        let field = app.textFields["Clean changes"]
        XCTAssertTrue(field.appears(within: 5))
        app.typeKey("a", modifierFlags: .command)
        app.typeText("23")

        // Act: + while the field is open, then Return
        app.buttons["More Clean Changes"].click()
        let closed = field.disappears(within: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: the field gave way to +, and Return saved its 1, not the
        // 23 typed
        XCTAssertTrue(closed)
        let saved = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Saved: 1 clean change.'"))
        XCTAssertTrue(saved.firstMatch.appears(within: 5))
    }

    @MainActor
    func testTimesUpSaysTheLastAndBestBesideTheCount() throws {
        // Arrange: a minute of 23 saved
        let app = drillAToD()
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(app.staticTexts[Self.howMany].appears(within: 10))
        app.buttons["Clean changes"].click()
        XCTAssertTrue(app.textFields["Clean changes"].appears(within: 5))
        app.typeKey("a", modifierFlags: .command)
        app.typeText("23\r")
        app.buttons["Save"].click()
        XCTAssertTrue(app.buttons["Another Minute"].appears(within: 5))

        // Act: another minute, over
        app.buttons["Another Minute"].click()

        // Assert: the count asked for beside the minute to beat
        XCTAssertTrue(app.staticTexts[Self.howMany].appears(within: 10))
        XCTAssertTrue(app.staticTexts["Last 23, best 23."].exists)
    }

    @MainActor
    func testTheDrillSaysWhatAChangeIsAndHowFast() throws {
        // Arrange: a count-in long enough to read
        let app = drillAToD(clickBPM: 30)
        XCTAssertTrue(app.staticTexts[Self.howTo].appears(within: 5))

        // Act
        app.buttons["Start the Minute"].click()

        // Assert: still said as the minute is counted in, with what clean is
        XCTAssertTrue(app.staticTexts[Self.countingIn].appears(within: 5))
        XCTAssertTrue(app.staticTexts[Self.howTo].exists)
        XCTAssertTrue(app.staticTexts[Self.cleanMeans].exists)
    }

    @MainActor
    func testTheMinuteIsAClockThatSaysTheSecondsLeft() throws {
        // Arrange: a whole minute, past its count-in
        let app = drillAToD(minuteSeconds: 60)
        app.buttons["Start the Minute"].click()
        let restart = app.buttons["Restart the Minute"]
        XCTAssertTrue(restart.appears(within: 5))
        XCTAssertTrue(restart.satisfies(within: 5) { $0.isEnabled })

        // Act: hold it, so it reads still
        app.typeKey("p", modifierFlags: [.command, .option])

        // Assert: VoiceOver hears the seconds left, not "s"
        XCTAssertTrue(
            app.staticTexts["Held while the session is paused."].appears(within: 5))
        let secondsLeft = "(5[0-9]|60) seconds left"
        let clock = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", secondsLeft, secondsLeft))
        XCTAssertTrue(clock.firstMatch.exists)
    }
}
