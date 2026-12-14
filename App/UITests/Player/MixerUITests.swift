import XCTest

/// The mixer's No guitar switch: the guitar part off for playing it
/// yourself, and back.
final class MixerUITests: UITestCase {
    /// The one switch a guitarist playing along wants, first in the mixer.
    @MainActor
    func testNoGuitarTurnsTheGuitarPartOffAndBack() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Show Mixer"].click()
        let noGuitar = app.switches["No guitar"]
        XCTAssertTrue(noGuitar.appears(within: 5))

        // Act: off
        noGuitar.click()

        // Assert: said under the player
        let off = app.staticTexts.matching(
            NSPredicate(
                format:
                    "label CONTAINS 'The guitar part is off' OR value CONTAINS 'The guitar part is off'"
            )
        ).firstMatch
        XCTAssertTrue(off.appears(within: 5))

        // Act: back
        noGuitar.click()

        // Assert: gone, and the switch with it
        XCTAssertTrue(off.disappears(within: 5))
        XCTAssertEqual(noGuitar.value as? Int, 0)
    }

    /// Playback › No Guitar, on G, as a pedal can send it.
    @MainActor
    func testNoGuitarIsInThePlaybackMenuOnG() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        let off = app.staticTexts.matching(
            NSPredicate(
                format:
                    "label CONTAINS 'The guitar part is off' OR value CONTAINS 'The guitar part is off'"
            )
        ).firstMatch

        // Act: G
        app.typeKey("g", modifierFlags: [])

        // Assert: off, said under the player
        XCTAssertTrue(off.appears(within: 5), "the guitar off")

        // Act: Playback › No Guitar
        app.menuBars.menuBarItems["Playback"].click()
        app.menuBars.menuItems["No Guitar"].click()

        // Assert: back
        XCTAssertTrue(off.disappears(within: 5), "the guitar back")
    }
}
