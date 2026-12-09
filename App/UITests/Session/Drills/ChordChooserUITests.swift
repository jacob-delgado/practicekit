import XCTest

/// Choosing how to play a song's chords, at a session's chord changes
/// step.
final class ChordChooserUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testACapoSaysWhichShapesArePlayedAndHowTheySound() throws {
        // Arrange: G and C at a 15-minute session's chord changes step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("15 min", drills: ["Chord changes"])
        // Tune, hear it first and the cold run, then the changes, before
        // the song
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Add Chords…"].waitForExistence(timeout: 5))
        app.buttons["Add Chords…"].click()
        app.popovers.textFields.firstMatch.click()
        app.typeText("G C\r")
        XCTAssertTrue(app.staticTexts["Chords: G C"].waitForExistence(timeout: 5))

        // Act
        app.radioButtons["Fret 3"].click()

        // Assert: the shapes held, and the chords they sound as
        let line = "With a capo at fret 3, you play E and A shapes; they sound as G and C."
        XCTAssertTrue(app.staticTexts[line].waitForExistence(timeout: 5))
    }
}
