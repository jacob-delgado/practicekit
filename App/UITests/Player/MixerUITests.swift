import XCTest

/// The mixer's No guitar switch: the guitar part off for playing it
/// yourself, and back; the mixer shown from the View menu; and in a
/// session, the window's sidebar put away for it, and the mixer kept open.
final class MixerUITests: UITestCase {
    /// In a session at the window's first size, ⌥⌘I shows the mixer and
    /// the window puts its sidebar away for it, as Focus does: the steps'
    /// panel and its coach stay where they are, and the player keeps its
    /// Show checkboxes in reach. Back to Play gives the sidebar back there,
    /// and Forward to the session puts it away again, the mixer kept open.
    /// The sidebar comes back as ⌥⌘I hides the mixer. The only check of
    /// the window's glue into the sidebar's rule (`SidebarGivesWay` reading
    /// `SessionModel.mixerKeptOpen` and Today showing), whose rule
    /// `SidebarHoldTests` pins, and of the player's minimum width.
    @MainActor
    func testTheMixerInASessionLeavesThePlayerRoom() throws {
        // Arrange: a session on Song A's step, at the window's first size,
        // started after a look at Play, which Back goes to
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.goToPlay()
        app.outlines["Songs"].staticTexts["Today"].click()
        app.startSession(song: "Song A")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.isHittable, "the sidebar shown")
        let cleanInThePanel = app.groups["Steps"].buttons["Clean"]
        XCTAssertTrue(cleanInThePanel.exists, "Clean in the steps' panel")

        // Act: the mixer shown
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: the sidebar away, the steps' panel where it was, and the
        // player keeps its room
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown")
        XCTAssertTrue(
            eventually(within: 5, for: "the sidebar to go") {
                !sidebar.exists || !sidebar.isHittable
            },
            "the sidebar put away")
        XCTAssertTrue(cleanInThePanel.isHittable, "the steps' panel stays, Clean in it")
        for shown in ["Each instrument", "Lyrics"] {
            XCTAssertTrue(
                app.toggle(named: shown).satisfies(within: 5) { $0.isHittable },
                "the player's \(shown) checkbox in reach")
        }

        // Act: Back, to Play, mid-session
        app.typeKey("[", modifierFlags: .command)

        // Assert: the sidebar back there, where the session needs no room
        XCTAssertTrue(app.checkBoxes["Drive pedal"].appears(within: 5), "on Play")
        XCTAssertTrue(sidebar.satisfies(within: 5) { $0.isHittable }, "the sidebar back on Play")

        // Act: Forward, to the session
        app.typeKey("]", modifierFlags: .command)

        // Assert: the mixer kept open, and the sidebar away again
        XCTAssertTrue(app.switches["No guitar"].appears(within: 10), "the mixer open again")
        XCTAssertTrue(
            eventually(within: 5, for: "the sidebar to go again") {
                !sidebar.exists || !sidebar.isHittable
            },
            "the sidebar put away again")

        // Act: the mixer hidden
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert
        XCTAssertTrue(app.switches["No guitar"].disappears(within: 5), "the mixer hidden")
        XCTAssertTrue(sidebar.satisfies(within: 5) { $0.isHittable }, "the sidebar back")
        XCTAssertTrue(cleanInThePanel.isHittable, "the steps' panel still there")
    }

    /// A sidebar the person hid stays hidden once the mixer, shown and
    /// hidden in a session, is put away: the window gives back the
    /// person's own choice, not the sidebar. The only check that
    /// `SidebarGivesWay` keeps it.
    @MainActor
    func testTheMixerHiddenLeavesTheSidebarAsThePersonLeftIt() throws {
        // Arrange: a session on Song A's step, the sidebar hidden
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        app.buttons["Hide Sidebar"].firstMatch.click()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(
            eventually(within: 5, for: "the sidebar to go") {
                !sidebar.exists || !sidebar.isHittable
            },
            "the sidebar hidden")

        // Act: the mixer shown
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: shown
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown")

        // Act: the mixer hidden
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: hidden, the sidebar as the person left it
        XCTAssertTrue(app.switches["No guitar"].disappears(within: 5), "the mixer hidden")
        XCTAssertFalse(
            sidebar.satisfies(within: 2) { $0.isHittable }, "the sidebar still hidden, as left")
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
        let coldRun = ColdRunUITests.text(ColdRunUITests.setUpLine, in: app)
        XCTAssertTrue(coldRun.appears(within: 10), "the cold run's step, set up")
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
