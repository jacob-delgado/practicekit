import XCTest

/// The song's click in the player's controls (docs/design.md, *Bottom of
/// every screen*): the beats in a bar and where the accent falls, as the
/// click plays them.
final class SongClickUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTheAccentStaysInTheBarWhenTheBarIsShorter() throws {
        // Arrange: the long song's click on, its accent moved to the last
        // of 4
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let click = app.checkBoxes["Click following the band; tempo not checked"]
        XCTAssertTrue(click.waitForExistence(timeout: 30))
        click.click()
        let moveAccent = app.buttons["Move Accent"]
        XCTAssertTrue(moveAccent.waitForExistence(timeout: 5))
        for _ in 0..<3 { moveAccent.click() }
        XCTAssertTrue(app.staticTexts["Accent on click 4 of 4"].waitForExistence(timeout: 5))

        // Act
        app.radioButtons["3"].click()

        // Assert: on the click the engine accents, the first of 3
        XCTAssertTrue(app.staticTexts["Accent on click 1 of 3"].waitForExistence(timeout: 5))
    }
}
