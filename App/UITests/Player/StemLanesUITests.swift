import XCTest

/// The player's waveform: a lane for each stem, and zoom.
final class StemLanesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openSong() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func text(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch
    }

    @MainActor
    func testShowStemsGivesALaneForEachAndMarksAMutedOne() throws {
        // Arrange
        let app = openSong()

        // Act: show the stems, then mute the guitar
        app.typeKey("l", modifierFlags: [.command, .shift])
        XCTAssertTrue(text(app, "Drums waveform").waitForExistence(timeout: 5))
        app.buttons["Show Mixer"].click()
        let mute = app.switches["Mute Guitar & Other"]
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.click()

        // Assert
        XCTAssertTrue(text(app, "What you hear waveform").exists)
        XCTAssertTrue(text(app, "Guitar & Other (not heard)").waitForExistence(timeout: 5))
    }

    /// What the player can show is on it, not only in the View menu.
    @MainActor
    func testTheWaveformsCheckboxesShowEachInstrument() throws {
        // Arrange
        let app = openSong()
        let instruments = app.checkBoxes["Each instrument"]
        XCTAssertTrue(instruments.waitForExistence(timeout: 5))

        // Act
        instruments.click()

        // Assert
        XCTAssertTrue(text(app, "Drums waveform").waitForExistence(timeout: 5))
        XCTAssertTrue(app.checkBoxes["Chords"].exists)
        XCTAssertTrue(app.checkBoxes["Tab"].exists)
        XCTAssertTrue(app.checkBoxes["Notes"].exists)
        XCTAssertTrue(app.checkBoxes["Lyrics"].exists)
    }

    @MainActor
    func testZoomingInByKeyShowsLessOfTheSong() throws {
        // Arrange
        let app = openSong()
        let zoom = app.staticTexts.matching(
            NSPredicate(format: "label == 'Zoom' AND value == 'Whole song'"))
        XCTAssertTrue(zoom.firstMatch.waitForExistence(timeout: 5))

        // Act
        app.typeKey("=", modifierFlags: .command)
        app.typeKey("=", modifierFlags: .command)

        // Assert
        let zoomed = app.staticTexts.matching(
            NSPredicate(format: "label == 'Zoom' AND value == '4×'"))
        XCTAssertTrue(zoomed.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testStemLanesPassTheAccessibilityAudit() throws {
        // Arrange
        let app = openSong()
        app.typeKey("l", modifierFlags: [.command, .shift])
        XCTAssertTrue(text(app, "Drums waveform").waitForExistence(timeout: 5))

        // Act & Assert
        try app.auditAccessibility()
    }
}
