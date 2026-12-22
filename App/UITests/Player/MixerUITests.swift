import XCTest

/// The mixer's No guitar switch: the guitar part off for playing it
/// yourself, and back; the mixer shown from the View menu; and a
/// session's steps giving way to it, and keeping it open.
final class MixerUITests: UITestCase {
    /// In a session at the window's first size, ⌥⌘I shows the mixer and
    /// the steps give way to it, the coach's Clean over the player, which
    /// keeps its Show checkboxes in reach; the steps' panel, Clean in it,
    /// comes back as ⌥⌘I hides it. The only check of the session's side
    /// (`SessionView.stepsGiveWay`, `SessionModel.showsMixer`) and of the
    /// player's minimum width.
    @MainActor
    func testTheMixerInASessionLeavesThePlayerRoom() throws {
        // Arrange: a session on Song A's step, at the window's first size
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        let cleanInThePanel = app.groups["Steps"].buttons["Clean"]
        XCTAssertTrue(cleanInThePanel.exists, "Clean in the steps' panel")

        // Act: the mixer shown
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: the steps narrow, the coach over the player, which keeps
        // its room
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown")
        XCTAssertTrue(cleanInThePanel.disappears(within: 5), "the steps' panel gives way")
        XCTAssertTrue(app.buttons["Clean"].isHittable, "the coach's Clean over the player")
        for shown in ["Each instrument", "Lyrics"] {
            XCTAssertTrue(
                app.toggle(named: shown).satisfies(within: 5) { $0.isHittable },
                "the player's \(shown) checkbox in reach")
        }

        // Act: the mixer hidden
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert
        XCTAssertTrue(app.switches["No guitar"].disappears(within: 5), "the mixer hidden")
        XCTAssertTrue(cleanInThePanel.appears(within: 5), "the steps' panel back")
    }

    /// The mixer opened on the cold run stays open on the next step, the
    /// same song's practice, as an inspector keeps its state in a window.
    /// The only check that `SessionModel.go(to:)` leaves
    /// `SessionModel.showsMixer` as it was.
    @MainActor
    func testTheMixerStaysOpenOnTheNextStep() throws {
        // Arrange: Song 120's cold run, the mixer shown
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.startSession("10 min", song: "Song 120")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        let coldRun = app.buttons["Bring the Guitar Back"]
        XCTAssertTrue(coldRun.appears(within: 10), "the cold run's step")
        app.typeKey("i", modifierFlags: [.option, .command])
        let noGuitar = app.switches["No guitar"]
        XCTAssertTrue(noGuitar.appears(within: 5), "the mixer shown")

        // Act: on to the song's practice
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert
        XCTAssertTrue(coldRun.disappears(within: 5), "on the next step")
        XCTAssertTrue(noGuitar.stays(for: 2), "the mixer still open")
    }

    /// View › Show Mixer opens it, and ⌥⌘I, the item's key, closes it:
    /// the only check of the menu's glue (`PlaybackCommands` toggling the
    /// player's `mixerShown`).
    @MainActor
    func testTheViewMenuShowsAndHidesTheMixer() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "the song open")
        let noGuitar = app.switches["No guitar"]

        // Act: View › Show Mixer
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Show Mixer"].click()

        // Assert: shown, the menu saying Hide
        XCTAssertTrue(noGuitar.appears(within: 5), "the mixer shown")
        app.menuBars.menuBarItems["View"].click()
        XCTAssertTrue(app.menuBars.menuItems["Hide Mixer"].appears(within: 5), "Hide Mixer")
        app.typeKey(.escape, modifierFlags: [])

        // Act: ⌥⌘I
        app.typeKey("i", modifierFlags: [.command, .option])

        // Assert
        XCTAssertTrue(noGuitar.disappears(within: 5), "the mixer hidden")
        XCTAssertTrue(app.buttons["Show Mixer"].exists, "the toolbar's button says Show")
    }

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
