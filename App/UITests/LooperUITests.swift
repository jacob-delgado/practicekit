import XCTest

/// Play's looper, under UI test keeping time without an audio engine.
final class LooperUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openLooper() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Turn Amp On"].waitForExistence(timeout: 5))
        app.scrollPlayToItsEnd()
        // Closed until opened: a test's settings start empty.
        app.scrollViews.containing(.button, identifier: "Turn Amp On").firstMatch
            .disclosureTriangles.firstMatch.click()
        let start = app.buttons["Start Looper"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        app.scrollPlayToItsEnd()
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
    func testTheLooperPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openLooper()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 5))

        // Act & Assert
        try app.auditAccessibility()
    }
}
