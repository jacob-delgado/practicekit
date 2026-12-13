import XCTest

/// The song's key in the player: the line under its title that says it
/// once it is found, and the Key control that moves it.
final class SongKeyUITests: UITestCase {
    @MainActor
    func testRaiseKeyShiftsTheKeyUpASemitone() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        let raise = app.buttons["Raise Key"]
        XCTAssertTrue(raise.appears(within: 10))

        // Act
        raise.click()

        // Assert
        XCTAssertTrue(Self.keyRaised(in: app).appears(within: 5))
    }

    /// The song's key is found a moment after the song shows, on a line
    /// above the controls, which holds its place from the start: a control
    /// is where it showed once the key is found, so a click aimed at it as
    /// the song shows lands on it.
    @MainActor
    func testAControlStaysPutAsTheSongsKeyIsFound() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        let raise = app.buttons["Raise Key"]
        XCTAssertTrue(raise.appears(within: 10))
        let shown = raise.frame

        // Act: the key is found
        let found = app.staticTexts.matching(.text(beginning: "Probably ")).firstMatch
        XCTAssertTrue(found.appears(within: 10), "the song's key found")

        // Assert
        XCTAssertEqual(raise.frame, shown)
    }

    /// The Key control, reading a fret up.
    @MainActor
    private static func keyRaised(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(format: "label == 'Key' AND value ENDSWITH[c] 'up 1 fret'")
        ).firstMatch
    }
}
