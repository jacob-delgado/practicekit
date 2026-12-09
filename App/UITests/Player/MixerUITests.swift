import XCTest

/// The mixer's No guitar switch: the guitar part off for playing it
/// yourself, and back.
final class MixerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The one switch a guitarist playing along wants, first in the mixer.
    @MainActor
    func testNoGuitarTurnsTheGuitarPartOffAndBack() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Show Mixer"].click()
        let noGuitar = app.switches["No guitar"]
        XCTAssertTrue(noGuitar.waitForExistence(timeout: 5))

        // Act: off
        noGuitar.click()

        // Assert: said under the player
        let off = app.staticTexts.matching(
            NSPredicate(
                format:
                    "label CONTAINS 'The guitar part is off' OR value CONTAINS 'The guitar part is off'"
            )
        ).firstMatch
        XCTAssertTrue(off.waitForExistence(timeout: 5))

        // Act: back
        noGuitar.click()

        // Assert: gone, and the switch with it
        XCTAssertTrue(off.waitForNonExistence(timeout: 5))
        XCTAssertEqual(noGuitar.value as? Int, 0)
    }
}
