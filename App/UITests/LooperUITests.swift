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
    /// ready to record again.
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

    @MainActor
    func testTheAmpGoingOffMidRecordingLeavesTheLayerOut() throws {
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
                "Paused while the amp is off. The layer being recorded wasn't kept. Turn the amp on to record."
            ).appears(within: 5))

        // Act: the amp back on, by the button beside the pause
        app.groups["Looper paused"].buttons["Turn Amp On"].click()

        // Assert: nothing kept to loop, ready to record again
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").appears(within: 5))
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

        // Assert: Play says why, and the looper is still to start, as
        // nothing plays to loop over
        XCTAssertTrue(app.buttons["Open Privacy Settings…"].appears(within: 5))
        XCTAssertTrue(app.buttons["Start Looper"].exists)
        XCTAssertFalse(app.buttons["Stop Looper"].exists)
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
