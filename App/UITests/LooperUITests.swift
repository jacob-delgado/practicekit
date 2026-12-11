import XCTest

/// Play's looper, under UI test keeping time without an audio engine.
final class LooperUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Play's looper opened and started, one bar long, in `library`.
    @MainActor
    private func openLooper(
        _ library: FixtureLibrary = FixtureLibrary(songs: ["Song A"])
    ) -> XCUIApplication {
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Turn Amp On"].waitForExistence(timeout: 5))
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

    @MainActor
    func testARecordingWaitsForTheBarThenLoops() throws {
        // Arrange: one bar at 90 BPM, under three seconds
        let app = openLooper()
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").waitForExistence(timeout: 5))

        // Act
        app.buttons["Record"].click()

        // Assert: it loops, and can be layered
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Overdub"].exists)
    }

    @MainActor
    func testOverdubUndoAndClear() throws {
        // Arrange: a first loop
        let app = openLooper()
        app.buttons["Record"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").waitForExistence(timeout: 10))

        // Act: a second layer, undone, then all cleared
        app.buttons["Overdub"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 2 layers.").waitForExistence(timeout: 10))
        app.buttons["Undo"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").waitForExistence(timeout: 5))
        app.buttons["Clear"].click()

        // Assert
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").waitForExistence(timeout: 5))
    }

    @MainActor
    func testTurningTheAmpOffPausesTheLoopUntilItComesBackOn() throws {
        // Arrange: a loop recorded
        let app = openLooper()
        app.buttons["Record"].click()
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").waitForExistence(timeout: 10))

        // Act: the amp off, from the bar
        app.groups["PlayerBar"].buttons["Turn Amp Off"].click()

        // Assert: paused, saying why, the loop kept
        XCTAssertTrue(
            status(
                app,
                "Paused while the amp is off. Your 1 layer is kept. Turn the amp on to keep looping."
            ).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Stop Looper"].exists)

        // Act: the amp back on, by Space as on Play
        app.typeKey(" ", modifierFlags: [])

        // Assert: the loop plays on
        XCTAssertTrue(status(app, "Looping 1 bar, 1 layer.").waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheAmpGoingOffMidRecordingLeavesTheLayerOut() throws {
        // Arrange: four bars being recorded, over ten seconds
        let app = openLooper()
        app.radioButtons["4 bars"].click()
        app.buttons["Record"].click()
        XCTAssertTrue(status(app, "Recording…").waitForExistence(timeout: 10))

        // Act: the amp off, from the bar
        app.groups["PlayerBar"].buttons["Turn Amp Off"].click()

        // Assert: said
        XCTAssertTrue(
            status(
                app,
                "Paused while the amp is off. The layer being recorded wasn't kept. Turn the amp on to record."
            ).waitForExistence(timeout: 5))

        // Act: the amp back on, by the button beside the pause
        app.groups["Looper paused"].buttons["Turn Amp On"].click()

        // Assert: nothing kept to loop, ready to record again
        XCTAssertTrue(
            status(app, "Ready: Record starts on the next bar.").waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheLooperStaysOffWhenTheAmpCantStart() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.microphoneRefused = true

        // Act: Start Looper, which turns the amp on, refused
        let app = openLooper(library)

        // Assert: Play says why, and the looper is still to start, as
        // nothing plays to loop over
        XCTAssertTrue(app.buttons["Open Privacy Settings…"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Start Looper"].exists)
        XCTAssertFalse(app.buttons["Stop Looper"].exists)
    }

    @MainActor
    func testTheLooperPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openLooper()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 5))

        // Act & Assert
        try app.auditAccessibility()
    }
}
