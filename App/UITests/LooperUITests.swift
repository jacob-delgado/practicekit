import XCTest

/// Play's looper, under UI test keeping time without an audio engine.
final class LooperUITests: UITestCase {
    /// Play's looper opened and started, one bar long, in `library`.
    @MainActor
    private func openLooper(
        _ library: FixtureLibrary = FixtureLibrary(songs: ["Song A"])
    ) -> XCUIApplication {
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Turn Amp On"].appears(within: 5))
        // Closed until opened: a test's settings start empty.
        let looper = app.scrollViews.containing(.button, identifier: "Turn Amp On").firstMatch
            .disclosureTriangles.firstMatch
        app.scrollPlay(toShow: looper)
        looper.click()
        let start = app.buttons["Start Looper"]
        app.scrollPlay(toShow: start)
        app.radioButtons["1 bar"].click()
        start.click()
        return app
    }

    @MainActor
    private func status(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", text, text))
            .firstMatch
    }

    /// A recording waits for the next bar, then loops it as one layer; an
    /// overdub adds a layer, Undo takes it off, and Clear leaves the looper
    /// ready to record again. Along the way: Undo during an overdub
    /// cancels it, as on a hardware looper.
    @MainActor
    func testARecordingLoopsAndOverdubUndoAndClearChangeIt() throws {
        // Arrange: one bar at 90 BPM, under three seconds
        let app = openLooper()
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").appears(within: 5))

        // Act: record
        app.buttons["Record"].click()

        // Assert: it loops, and can be layered
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").appears(within: 10))
        XCTAssertTrue(app.buttons["Overdub"].exists)

        // Act: an overdub cancelled as it waits, or, pressed just before
        // the loop's top, as it records
        app.buttons["Overdub"].click()
        let overdub = firstToAppear(
            status(app, "Waiting for the top of the loop…"), or: status(app, "Recording…"),
            within: 5)
        XCTAssertNotNil(overdub, "the overdub armed or recording")
        app.buttons["Undo"].click()

        // Assert: the one layer loops on, and no second comes, a loop on
        let undone = ContinuousClock.now
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").appears(within: 5), "cancelled")
        XCTAssertTrue(
            status(app, "Looping 1 bar, 2 layers.").staysAway(for: 4, since: undone),
            "the overdub cancelled, not recorded")

        // Act: a second layer, undone, then all cleared
        app.buttons["Overdub"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 2 layers.").appears(within: 10))
        app.buttons["Undo"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").appears(within: 5))
        app.buttons["Clear"].click()

        // Assert: ready to record again
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").appears(within: 5))
    }

    /// Stop Looper keeps the layers, as a hardware looper's Stop does:
    /// Start Looper plays them on, an overdub adding to them, Stop as one
    /// records keeps it with them, and Clear, beside it, lets them go,
    /// which Edit › Undo Clear Looper puts back and Redo clears again,
    /// until the looper starts afresh.
    @MainActor
    func testStopKeepsTheLayersUntilClear() throws {
        // Arrange: a loop recorded
        let app = openLooper()
        app.buttons["Record"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").appears(within: 10))

        // Act: stop
        app.buttons["Stop Looper"].click()

        // Assert: stopped, the layer kept, saying how to go on
        XCTAssertTrue(
            status(
                app,
                "Stopped. Your 1 layer is kept: Start Looper plays it from the top. Clear it to "
                    + "change the tempo or length."
            ).appears(within: 5), "the layer kept")
        XCTAssertTrue(app.buttons["Clear"].isEnabled, "Clear beside Start Looper")

        // Act: start again, and overdub on the kept layer
        app.buttons["Start Looper"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").appears(within: 5), "played on")
        app.buttons["Overdub"].click()

        // Assert: the kept layer survived the start, a second on it
        XCTAssertTrue(
            status(app, "Looping 1 bar, 2 layers.").appears(within: 10), "overdubbed on it")

        // Act: Stop as a third layer records, as a looper punches out
        app.buttons["Overdub"].click()
        XCTAssertTrue(status(app, "Recording…").appears(within: 10), "the overdub recording")
        app.buttons["Stop Looper"].click()

        // Assert: the overdub kept with the others, as far as played
        XCTAssertTrue(
            status(
                app,
                "Stopped. Your 3 layers are kept: Start Looper plays them from the top. Clear "
                    + "them to change the tempo or length."
            ).appears(within: 5), "the overdub kept")

        // Act: clear
        app.buttons["Clear"].click()

        // Assert: nothing kept
        XCTAssertTrue(app.buttons["Clear"].disappears(within: 5), "cleared")

        // Act: Edit › Undo Clear Looper
        app.typeKey("z", modifierFlags: .command)

        // Assert: kept again, stopped
        let keptAgain = status(
            app,
            "Stopped. Your 3 layers are kept: Start Looper plays them from the top. Clear them "
                + "to change the tempo or length.")
        XCTAssertTrue(keptAgain.appears(within: 5), "Undo puts the layers back")

        // Act: Redo
        app.typeKey("z", modifierFlags: [.command, .shift])

        // Assert: cleared again, and a start records afresh, with no Clear
        // left to undo
        XCTAssertTrue(app.buttons["Clear"].disappears(within: 5), "Redo clears them again")
        app.buttons["Start Looper"].click()
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").appears(within: 5),
            "empty once started")
        XCTAssertFalse(app.isEditItemEnabled("undo:"), "no Clear to undo once started")
    }

    /// Choosing someone else lets the looper's layers go, where Stop
    /// Looper keeps them: one person's playing isn't looped for another.
    ///
    /// The only check of the switch's call (`WindowModels.stop`, which
    /// calls `LooperModel.stopAndClear`);
    /// LooperEngagementTests.clearingAStoppedLooperLetsItsLayersGo pins
    /// the rule.
    @MainActor
    func testChoosingSomeoneElseLetsTheLayersGo() throws {
        // Arrange: Sam's loop recorded
        let app = openLooper(FixtureLibrary(songs: ["Song A"], people: ["Alex", "Sam"]))
        app.buttons["Record"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").appears(within: 10))

        // Act: Alex chosen
        personMenu(in: app).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the looper off and empty, nothing kept to start again,
        // once opened: open or closed is each person's own, and Alex's is
        // closed
        waitUntil(personMenu(in: app), reads: "Who's practicing: Alex")
        let looper = app.scrollViews
            .containing(NSPredicate(format: "label BEGINSWITH %@", "Turn Amp")).firstMatch
            .disclosureTriangles.firstMatch
        app.scrollPlay(toShow: looper)
        looper.click()
        let start = app.buttons["Start Looper"]
        XCTAssertTrue(start.appears(within: 10), "the looper stopped")
        XCTAssertFalse(app.buttons["Clear"].exists, "no layers kept")
        app.scrollPlay(toShow: start)
        start.click()
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").appears(within: 5),
            "empty for Alex")
    }

    @MainActor
    func testTurningTheAmpOffPausesTheLoopUntilItComesBackOn() throws {
        // Arrange: a loop recorded
        let app = openLooper()
        app.buttons["Record"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").appears(within: 10))

        // Act: the amp off, from the bar
        app.groups["PlayerBar"].buttons["Turn Amp Off"].click()

        // Assert: paused, saying why, the loop kept
        XCTAssertTrue(
            status(
                app,
                "Paused while the amp is off. Your 1 layer is kept. Turn the amp on to keep looping."
            ).appears(within: 5))
        XCTAssertTrue(app.buttons["Stop Looper"].exists)

        // Act: the amp back on, by Space as on Play
        app.typeKey(" ", modifierFlags: [])

        // Assert: the loop plays on
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").appears(within: 5))
    }

    /// The sound devices changing as the amp comes back on pauses the
    /// looper again, saying so in the words of Play's note, over its own
    /// Turn Amp On.
    @MainActor
    func testTheSoundDevicesChangingPausesTheLoopWithItsOwnWayOn() throws {
        // Arrange: a loop recorded, the amp off, the devices to change as
        // it starts again
        var library = FixtureLibrary(songs: ["Song A"])
        library.soundDevicesChangeAsPlayStartsAgain = true
        let app = openLooper(library)
        app.buttons["Record"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").appears(within: 10))
        app.groups["PlayerBar"].buttons["Turn Amp Off"].click()
        let paused = app.groups["Looper paused"]
        XCTAssertTrue(paused.buttons["Turn Amp On"].appears(within: 5), "paused, amp off")

        // Act
        paused.buttons["Turn Amp On"].click()

        // Assert
        XCTAssertTrue(
            status(
                app,
                "Paused: your Mac's sound devices changed. Your 1 layer is kept. "
                    + "Choose Turn Amp On to keep looping."
            ).appears(within: 5), "the pause says the devices changed")
        XCTAssertTrue(paused.buttons["Turn Amp On"].exists, "its own way on")
    }

    /// The first loop cut short is left out, by the amp going off or by
    /// Stop Looper, which says so until the next Start.
    @MainActor
    func testAFirstLoopCutShortIsLeftOut() throws {
        // Arrange: four bars being recorded, over ten seconds
        let app = openLooper()
        app.radioButtons["4 bars"].click()
        app.buttons["Record"].click()
        XCTAssertTrue(status(app, "Recording…").appears(within: 10))

        // Act: the amp off, from the bar
        app.groups["PlayerBar"].buttons["Turn Amp Off"].click()

        // Assert: said
        XCTAssertTrue(
            status(
                app,
                "Paused while the amp is off. The layer you were recording was left out. Turn the "
                    + "amp on to record."
            ).appears(within: 5))

        // Act: the amp back on, by the button beside the pause
        app.groups["Looper paused"].buttons["Turn Amp On"].click()

        // Assert: nothing kept to loop, ready to record again
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").appears(within: 5))

        // Act: recording again, then Stop Looper as it records
        app.buttons["Record"].click()
        XCTAssertTrue(status(app, "Recording…").appears(within: 10), "recording again")
        app.buttons["Stop Looper"].click()

        // Assert: off, saying the take went
        let cut = status(app, "Stopped before the first loop finished, so nothing was kept.")
        XCTAssertTrue(cut.appears(within: 5), "Stop's cut said")
        XCTAssertFalse(app.buttons["Clear"].exists, "nothing kept to clear")

        // Act: start again
        app.buttons["Start Looper"].click()

        // Assert: said until then
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").appears(within: 5), "started")
        XCTAssertFalse(cut.exists, "the cut no longer said")
    }

    /// The only check of the looper's own guard (`LooperModel.start`,
    /// which starts nothing unless Play plays);
    /// LooperEngagementTests.theLooperStaysOffInARigThatCantPlay pins
    /// the rule.
    @MainActor
    func testTheLooperStaysOffWhenTheAmpCantStart() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.microphoneRefused = true

        // Act: Start Looper, which turns the amp on, refused
        let app = openLooper(library)

        // Assert: the looper says why under Start Looper, where it was
        // pressed, with the button that puts it right, and is still to
        // start, as nothing plays to loop over
        let putRight = app.groups["Looper can't start"].buttons["Open Privacy Settings"]
        XCTAssertTrue(putRight.appears(within: 5), "why, under Start Looper")
        XCTAssertTrue(putRight.isHittable, "in sight where Start Looper was pressed")
        XCTAssertTrue(app.buttons["Start Looper"].exists, "still to start")
        XCTAssertFalse(app.buttons["Stop Looper"].exists, "not started")
    }

    @MainActor
    func testTheLooperPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openLooper()
        XCTAssertTrue(app.buttons["Record"].appears(within: 5))

        // Act & Assert
        try app.auditAccessibility()
    }
}
