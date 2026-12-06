import XCTest

/// The click in the bar on every screen (docs/design.md, *Bottom of every
/// screen*): practicing with a metronome is how slow and right becomes fast
/// and right, so it is never more than a key away.
final class ClickUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func bar(_ app: XCUIApplication) -> XCUIElement { app.groups["PlayerBar"] }

    @MainActor
    func testTheClickIsInTheBarOnEveryScreen() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 10))

        // Act & Assert: Today, a song, Theory and Cards, the Journal
        for screen in ["Today", "Song A", "Theory and Cards", "Journal"] {
            sidebar.staticTexts[screen].click()
            XCTAssertTrue(
                bar(app).buttons["Start the Click"].waitForExistence(timeout: 10), "on \(screen)")
        }
        try app.auditAccessibility()
    }

    @MainActor
    func testCommandKStartsAndStopsTheClick() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(bar(app).buttons["Start the Click"].waitForExistence(timeout: 10))

        // Act
        app.typeKey("k", modifierFlags: .command)
        let started = bar(app).buttons["Stop the Click"].waitForExistence(timeout: 5)
        app.typeKey("k", modifierFlags: .command)

        // Assert
        XCTAssertTrue(started)
        XCTAssertTrue(bar(app).buttons["Start the Click"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testFasterSlowerAndTheMetronomeWindow() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(bar(app).buttons["100 BPM"].waitForExistence(timeout: 10))

        // Act: faster twice, slower once, then the tempo opens the window
        bar(app).buttons["Faster"].click()
        bar(app).buttons["Faster"].click()
        bar(app).buttons["Slower"].click()
        let tempo = bar(app).buttons["105 BPM"].waitForExistence(timeout: 5)
        bar(app).buttons["105 BPM"].click()

        // Assert
        XCTAssertTrue(tempo)
        XCTAssertTrue(app.windows["Metronome"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAScaleStepStartsTheClickAtItsTempo() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act: a session of only the scale
        app.startSession(song: nil, drills: ["Scale"])
        let clicking = bar(app).buttons["Stop the Click"].waitForExistence(timeout: 5)
        let atEighty = bar(app).buttons["80 BPM"].exists
        bar(app).buttons["Stop the Click"].click()

        // Assert: started at the gate's tempo; turned off, the bar says so
        XCTAssertTrue(clicking)
        XCTAssertTrue(atEighty)
        XCTAssertTrue(
            bar(app).staticTexts["Click off: this step plays at 80 BPM"].waitForExistence(
                timeout: 5))
    }

}
