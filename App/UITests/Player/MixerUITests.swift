import XCTest

/// The mixer's No guitar switch: the guitar part off for playing it
/// yourself, and back; the mixer shown from the View menu; and in a
/// session, the window's sidebar put away for it, and the mixer kept open.
final class MixerUITests: UITestCase {
    /// In a session at the window's first size, ⌥⌘I shows the mixer and
    /// the window puts its sidebar away for it, as Focus does: the steps'
    /// panel and its coach stay where they are, and the player keeps its
    /// Show checkboxes in reach, and its section's Rig choice whole between
    /// the steps and the mixer, where it ran past both. Back to Play gives the sidebar back there,
    /// and Forward to the session puts it away again, the mixer kept open.
    /// The sidebar comes back as ⌥⌘I hides the mixer. Along the way, the
    /// window gives back the person's own choice, not the sidebar: one
    /// they hid stays hidden once the mixer is hidden again, and one they
    /// show while the mixer has it away stays shown. The only check of
    /// the window's glue into the sidebar's rule (`SidebarGivesWay` reading
    /// `SessionModel.mixerKeptOpen` and Today showing, and the person's
    /// sidebar toggle reaching its columns), whose rule `SidebarHoldTests`
    /// pins, and of the player's minimum width.
    @MainActor
    func testTheMixerInASessionLeavesThePlayerRoom() throws {
        // Arrange: a session on Song Parts' step, at the window's first size
        let app = sessionOnASongWithPartsAfterAPlayLook()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.isHittable, "the sidebar shown")
        let cleanInThePanel = app.groups["Steps"].buttons["Clean"]
        XCTAssertTrue(cleanInThePanel.exists, "Clean in the steps' panel")
        let noGuitar = app.switches["No guitar"]
        let outOfReach: (XCUIElement) -> Bool = { !$0.exists || !$0.isHittable }

        // Act: the mixer shown
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: the sidebar away, the steps' panel where it was, and the
        // player keeps its room
        XCTAssertTrue(noGuitar.appears(within: 5), "the mixer shown")
        XCTAssertTrue(
            eventually(within: 5, for: "the sidebar to go") { outOfReach(sidebar) },
            "the sidebar put away")
        XCTAssertTrue(cleanInThePanel.isHittable, "the steps' panel stays, Clean in it")
        for shown in ["Each instrument", "Lyrics"] {
            XCTAssertTrue(
                app.toggle(named: shown).satisfies(within: 5) { $0.isHittable },
                "the player's \(shown) checkbox in reach")
        }
        assertTheRigChoiceIsWhole(in: app)

        // Act: Back, to Play, mid-session
        app.typeKey("[", modifierFlags: .command)

        // Assert: the sidebar back there, where the session needs no room
        XCTAssertTrue(app.checkBoxes["Drive pedal"].appears(within: 5), "on Play")
        XCTAssertTrue(sidebar.satisfies(within: 5) { $0.isHittable }, "the sidebar back on Play")

        // Act: Forward, to the session
        app.typeKey("]", modifierFlags: .command)

        // Assert: the mixer kept open, and the sidebar away again
        XCTAssertTrue(noGuitar.appears(within: 10), "the mixer open again")
        XCTAssertTrue(
            eventually(within: 5, for: "the sidebar to go again") { outOfReach(sidebar) },
            "the sidebar put away again")

        // Act: the mixer hidden
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert
        XCTAssertTrue(noGuitar.disappears(within: 5), "the mixer hidden")
        XCTAssertTrue(sidebar.satisfies(within: 5) { $0.isHittable }, "the sidebar back")
        XCTAssertTrue(cleanInThePanel.isHittable, "the steps' panel still there")

        // Act: the sidebar hidden by the person
        app.buttons["Hide Sidebar"].firstMatch.click()

        // Assert
        XCTAssertTrue(
            eventually(within: 5, for: "the sidebar to go") { outOfReach(sidebar) },
            "the sidebar hidden by the person")

        // Act: the mixer shown
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert
        XCTAssertTrue(noGuitar.appears(within: 5), "the mixer shown over the hidden sidebar")

        // Act: the mixer hidden again
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: the sidebar as the person left it, hidden, past the moment
        // it would have come back
        XCTAssertTrue(noGuitar.disappears(within: 5), "the mixer hidden again")
        XCTAssertTrue(sidebar.keeps(for: 3, outOfReach), "the sidebar still hidden, as left")

        // Act: the mixer shown once more
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert
        XCTAssertTrue(noGuitar.appears(within: 5), "the mixer shown once more")

        // Act: the sidebar shown by the person, the mixer beside it
        app.buttons["Show Sidebar"].firstMatch.click()

        // Assert
        XCTAssertTrue(sidebar.satisfies(within: 5) { $0.isHittable }, "the sidebar shown")
        XCTAssertTrue(noGuitar.exists, "the mixer still shown beside it")

        // Act: the mixer hidden
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: the sidebar the person showed stays theirs
        XCTAssertTrue(noGuitar.disappears(within: 5), "the mixer hidden")
        XCTAssertTrue(
            sidebar.keeps(for: 3) { $0.exists && $0.isHittable }, "the sidebar still shown")
    }

    /// The window at its smallest, against its screen's trailing edge,
    /// the player's status whole beside the sidebar; a session's mixer
    /// opened, the sidebar hidden: the window makes room for the mixer
    /// beside the steps and the player, so the Rig choice and the player's
    /// title lie whole between them, the title on one line, as the window
    /// lays it out with the sidebar hidden, the status on one line and its
    /// Change… whole, and stays on its screen. The sidebar the person
    /// shows beside the mixer gets room too, where the screen holds it,
    /// the window still on its screen. Closing the mixer gives the width
    /// back. A picture of the window at each, kept, shows the room in the
    /// run's look. The only check of the window's glue into the room's
    /// rule (`RoomForTheSessionsMixer` reading `SessionRoom`, the columns
    /// and the window's screen), whose rule `SidebarHoldTests` pins.
    @MainActor
    func testTheSmallestWindowMakesRoomForTheSessionsMixer() throws {
        // Arrange: Song Parts' step, in the window at its smallest, at the
        // screen's trailing edge, its status whole beside the sidebar; then
        // the sidebar hidden, so the player's title is on one line
        var library = FixtureLibrary(songs: ["Song Parts"], screen: "800x600")
        library.windowAtTrailingEdge = true
        let app = library.launch()
        app.startSession(song: "Song Parts")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        keepPicture(of: app, named: "session-sidebar-smallest-window")
        assertTheStatusIsWhole(in: app)
        app.buttons["Hide Sidebar"].firstMatch.click()
        XCTAssertTrue(
            app.outlines["Songs"].satisfies(within: 5) { !$0.exists || !$0.isHittable },
            "the sidebar hidden")
        let oneLineTitle = try XCTUnwrap(playersTitle("Song Parts", in: app), "the title")
        let titleHeight = oneLineTitle.frame.height
        let smallest = app.windows.firstMatch.frame
        keepPicture(of: app, named: "session-smallest-window")

        // Act: the mixer shown
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: room for it, on the window's screen
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown")
        keepPicture(of: app, named: "session-mixer-smallest-window")
        assertTheRigChoiceIsWhole(in: app)
        assertThePlayersTitleIsWhole("Song Parts", noTallerThan: titleHeight, in: app)
        assertTheStatusIsWhole(in: app)
        assertTheWindowIsOnItsScreen(app)

        // Act: the sidebar shown beside the mixer
        app.buttons["Show Sidebar"].firstMatch.click()

        // Assert: room for the sidebar too, where the screen holds it
        // beside the mixer's room; the window on its screen
        XCTAssertTrue(
            app.outlines["Songs"].satisfies(within: 5) { $0.isHittable }, "the sidebar shown")
        XCTAssertTrue(app.switches["No guitar"].exists, "the mixer still shown beside it")
        keepPicture(of: app, named: "session-mixer-sidebar-smallest-window")
        if screenFrame(of: app).width >= Self.roomForTheMixer + 240 {
            assertTheRigChoiceIsWhole(in: app)
            assertThePlayersTitleIsWhole("Song Parts", noTallerThan: titleHeight, in: app)
            assertTheStatusIsWhole(in: app)
        }
        assertTheWindowIsOnItsScreen(app)

        // Act: the mixer closed
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: the window as before the mixer opened
        XCTAssertTrue(app.switches["No guitar"].disappears(within: 5), "the mixer closed")
        assertTheWindowIsBack(at: smallest, in: app)
    }

    /// The mixer opened at the window's least, against its screen's
    /// trailing edge, the sidebar shown: closing it puts the window back
    /// where it was, as wide as it was, the sidebar back beside the steps.
    @MainActor
    func testTheMixerOpenedBesideTheSidebarGivesTheWindowBack() throws {
        // Arrange: Song Parts' step in the smallest window, at the screen's
        // trailing edge, the sidebar shown
        var library = FixtureLibrary(songs: ["Song Parts"], screen: "800x600")
        library.windowAtTrailingEdge = true
        let app = library.launch()
        app.startSession(song: "Song Parts")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        let start = app.windows.firstMatch.frame
        app.typeKey("i", modifierFlags: [.option, .command])
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown")
        XCTAssertTrue(
            eventually(within: 5, for: "the room") {
                app.windows.firstMatch.frame.width > start.width
            },
            "the window grown for the mixer")

        // Act
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert
        XCTAssertTrue(app.switches["No guitar"].disappears(within: 5), "the mixer closed")
        assertTheWindowIsBack(at: start, in: app)
        XCTAssertTrue(
            app.outlines["Songs"].satisfies(within: 5) { $0.isHittable }, "the sidebar back")
    }

    /// A session on the step of Song Parts, whose sections are marked, at
    /// the window's first size, started after a look at Play, which Back
    /// goes to.
    @MainActor
    private func sessionOnASongWithPartsAfterAPlayLook(
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song Parts"]).launch()
        app.goToPlay()
        app.outlines["Songs"].staticTexts["Today"].click()
        app.startSession(song: "Song Parts")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(
            app.staticTexts["100%"].appears(within: 10), "the song loaded", file: file, line: line)
        return app
    }

    /// The window's least width with the mixer kept open: the steps' 301,
    /// the player's floor of 240 and the mixer at its widest, 360.
    private static let roomForTheMixer = 901.0

    /// Where the Mac places the window, a session's mixer open: showing
    /// the sidebar beside it grows the window left, as far as its screen
    /// allows, so the steps, the player and the mixer hold still, where
    /// grown right they all slid 240 points under the pointer.
    @MainActor
    func testShowingTheSidebarBesideTheMixerGrowsTheWindowLeft() throws {
        // Arrange: Song Parts' step in the smallest window, the mixer shown
        let app = FixtureLibrary(songs: ["Song Parts"], screen: "800x600").launch()
        app.startSession(song: "Song Parts")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        app.typeKey("i", modifierFlags: [.option, .command])
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown")
        let window = app.windows.firstMatch
        XCTAssertTrue(
            eventually(within: 5, for: "the room") {
                window.frame.width >= Self.roomForTheMixer - 1
            },
            "the window grown for the mixer")
        let before = window.frame
        let screen = screenFrame(of: app)

        // Act
        app.buttons["Show Sidebar"].firstMatch.click()

        // Assert: grown, its left edge moved left as far as the screen
        // allows
        XCTAssertTrue(
            app.outlines["Songs"].satisfies(within: 5) { $0.isHittable }, "the sidebar shown")
        XCTAssertTrue(
            eventually(within: 5, for: "the room for the sidebar") {
                window.frame.width > before.width
            },
            "the window grown for the sidebar")
        let growth = window.frame.width - before.width
        let expected = max(screen.minX, before.minX - growth)
        XCTAssertEqual(
            window.frame.minX, expected, accuracy: 1,
            "grown left from \(before.minX) by \(growth)")
        assertTheWindowIsOnItsScreen(app)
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

        // Assert: shown, the toolbar's Mixer on, the menu saying Hide
        XCTAssertTrue(noGuitar.appears(within: 5), "the mixer shown")
        XCTAssertEqual(app.mixerToggle.value as? Int, 1, "the toolbar's Mixer on")
        app.menuBars.menuBarItems["View"].click()
        XCTAssertTrue(app.menuBars.menuItems["Hide Mixer"].appears(within: 5), "Hide Mixer")
        app.typeKey(.escape, modifierFlags: [])

        // Act: ⌥⌘I
        app.typeKey("i", modifierFlags: [.command, .option])

        // Assert
        XCTAssertTrue(noGuitar.disappears(within: 5), "the mixer hidden")
        XCTAssertEqual(app.mixerToggle.value as? Int, 0, "the toolbar's Mixer off")
    }

    /// The one switch a guitarist playing along wants, first in the mixer.
    @MainActor
    func testNoGuitarTurnsTheGuitarPartOffAndBack() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.mixerToggle.click()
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

/// What the room for the session's mixer is checked by: where the
/// player's title, its Rig choice and the window lie, and a picture of
/// the window.
extension MixerUITests {
    /// The player's status, "Not sorted yet", on one line, as long as the
    /// waveform's "Show:" is high, and Change… beside or under it with
    /// its title whole, between the steps and the mixer, or the window's
    /// edge while the mixer is put away.
    @MainActor
    private func assertTheStatusIsWhole(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let stepsEdge = app.groups["Steps"].frame.maxX
        let status = app.staticTexts["Not sorted yet"]
        let change = app.buttons["Change…"]
        XCTAssertTrue(status.appears(within: 5), "the status as a line", file: file, line: line)
        XCTAssertLessThanOrEqual(
            status.frame.height, app.staticTexts["Show:"].frame.height + 2,
            "the status on one line", file: file, line: line)
        XCTAssertGreaterThanOrEqual(
            change.frame.width, Self.wholeChange, "Change… whole", file: file, line: line)
        XCTAssertGreaterThanOrEqual(
            change.frame.minX, stepsEdge, "Change… clear of the steps", file: file, line: line)
        let mixer = mixer(in: app)
        let rightEdge = mixer.exists ? mixer.frame.minX : app.windows.firstMatch.frame.maxX
        XCTAssertLessThanOrEqual(
            change.frame.maxX, rightEdge, "Change… clear of the mixer and the window's edge",
            file: file, line: line)
    }

    /// The window back at `frame`, its left edge and its width, on its
    /// screen.
    @MainActor
    private func assertTheWindowIsBack(
        at frame: CGRect, in app: XCUIApplication, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let window = app.windows.firstMatch
        XCTAssertTrue(
            eventually(within: 5, for: "the width given back") {
                abs(window.frame.width - frame.width) < 1
            },
            "the window \(frame.width) wide again, not \(window.frame.width)", file: file,
            line: line)
        XCTAssertEqual(
            window.frame.minX, frame.minX, accuracy: 1, "the window back where it was",
            file: file, line: line)
        assertTheWindowIsOnItsScreen(app, file: file, line: line)
    }

    /// The narrowest a push button titled Change… is whole.
    private static let wholeChange: CGFloat = 70

    /// A picture of `app`'s window, kept with the run's results whether
    /// the test passes or not.
    @MainActor
    private func keepPicture(of app: XCUIApplication, named name: String) {
        let picture = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    /// The section's Rig choice, its segments, lies whole between the
    /// steps' panel and the mixer.
    @MainActor
    private func assertTheRigChoiceIsWhole(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let section = app.groups["Section"]
        let keep = section.radioButtons["Keep"]
        XCTAssertTrue(
            keep.appears(within: 5), "the section's Rig choice", file: file, line: line)
        XCTAssertGreaterThanOrEqual(
            keep.frame.minX, app.groups["Steps"].frame.maxX, "Rig's Keep clear of the steps",
            file: file, line: line)
        XCTAssertLessThanOrEqual(
            section.radioButtons["D"].frame.maxX, mixer(in: app).frame.minX,
            "Rig's D clear of the mixer", file: file, line: line)
    }

    /// The player's title, `song`, lies whole between the steps' panel
    /// and the mixer, no taller than `height`, as many lines as before.
    @MainActor
    private func assertThePlayersTitleIsWhole(
        _ song: String, noTallerThan height: CGFloat, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        guard let title = playersTitle(song, in: app) else {
            XCTFail("the player's title beside the steps", file: file, line: line)
            return
        }
        XCTAssertGreaterThanOrEqual(
            title.frame.minX, app.groups["Steps"].frame.maxX, "the title clear of the steps",
            file: file, line: line)
        XCTAssertLessThanOrEqual(
            title.frame.maxX, mixer(in: app).frame.minX, "the title clear of the mixer",
            file: file, line: line)
        XCTAssertLessThanOrEqual(
            title.frame.height, height, "the title on no more lines", file: file, line: line)
    }

    /// The player's title, `song`, beside the steps' panel.
    @MainActor
    private func playersTitle(_ song: String, in app: XCUIApplication) -> XCUIElement? {
        let stepsEdge = app.groups["Steps"].frame.maxX
        return app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", song, song)
        ).allElementsBoundByIndex.first { $0.frame.midX > stepsEdge }
    }

    /// `app`'s window lies on its screen, the main one, edge to edge.
    @MainActor
    private func assertTheWindowIsOnItsScreen(
        _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let window = app.windows.firstMatch.frame
        let screen = screenFrame(of: app)
        XCTAssertGreaterThanOrEqual(
            window.minX, screen.minX, "the window's left edge on its screen", file: file,
            line: line)
        XCTAssertLessThanOrEqual(
            window.maxX, screen.maxX, "the window's right edge on its screen", file: file,
            line: line)
    }

    /// The main screen's frame, as its menu bar spans it.
    @MainActor
    private func screenFrame(of app: XCUIApplication) -> CGRect {
        app.menuBars.firstMatch.frame
    }

    /// The mixer, as the inspector beside the player.
    @MainActor
    private func mixer(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "Inspector").firstMatch
    }
}

/// The toolbar's Mixer, a toggle on while the mixer shows.
extension XCUIApplication {
    @MainActor var mixerToggle: XCUIElement {
        toolbars.descendants(matching: .any)["Mixer"].firstMatch
    }
}
