import XCTest

/// The session's window around the mixer kept open: the room it makes
/// for the mixer and the sidebar, what it gives back as the mixer closes,
/// and the dividers, which stop at the player's floor and never resize
/// it.
final class MixerWindowUITests: UITestCase {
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
        assertTheSidebarIsWhole(in: app)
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
        let stepsBefore = app.groups["Steps"].frame.minX
        app.buttons["Show Sidebar"].firstMatch.click()

        // Assert: room for the sidebar too, where the screen holds it
        // beside the mixer's room; the window on its screen
        XCTAssertTrue(
            app.outlines["Songs"].satisfies(within: 5) { $0.isHittable }, "the sidebar shown")
        XCTAssertTrue(app.switches["No guitar"].exists, "the mixer still shown beside it")
        keepPicture(of: app, named: "session-mixer-sidebar-smallest-window")
        if screenFrame(of: app).width >= Self.roomForTheMixer + 240 {
            assertTheSidebarIsWhole(in: app)
            XCTAssertEqual(
                app.groups["Steps"].frame.minX, stepsBefore, accuracy: 1, "the steps held still")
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

    /// The window's least width with the mixer kept open: the steps' 301,
    /// the player's floor of 240 and the mixer as it first opens, 300.
    private static let roomForTheMixer = 841.0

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
        let stepsBefore = app.groups["Steps"].frame.minX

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
        assertTheSidebarIsWhole(in: app)
        if expected > screen.minX {
            XCTAssertEqual(
                app.groups["Steps"].frame.minX, stepsBefore, accuracy: 1, "the steps held still")
        }
    }

    /// A divider dragged never resizes the window, as a Mac's divider
    /// whose drag can't resize its window: the mixer dragged wider in
    /// the room made for it, and the sidebar dragged wider beside it, each
    /// stop where the player keeps its floor, the Rig choice whole
    /// between the steps and the mixer; the sidebar dragged narrower, where
    /// the screen holds the room for both, gives the mixer that room. The
    /// only check of the columns' glue into the rule (`ColumnWidths`, read
    /// by `SidebarColumnWidth` and `MixerColumn`), whose rule
    /// `SidebarHoldTests` pins.
    @MainActor
    func testADividerDraggedStopsAtThePlayersFloorAndNeverResizesTheWindow() throws {
        // Arrange: Song Parts' step in the smallest window, the mixer shown
        let app = FixtureLibrary(songs: ["Song Parts"], screen: "800x600").launch()
        app.startSession(song: "Song Parts")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        app.typeKey("i", modifierFlags: [.option, .command])
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown")
        let window = app.windows.firstMatch
        let mixer = mixer(in: app)
        XCTAssertTrue(
            eventually(within: 5, for: "the room") {
                window.frame.width >= Self.roomForTheMixer - 1
            },
            "the window grown for the mixer")
        let roomForTheMixer = window.frame
        let mixerWidth = mixer.frame.width

        // Act: the mixer's divider dragged wider
        drag(dividerAt: mixer.frame.minX - 1, by: -120, in: app)

        // Assert: stopped at the player's floor, the window held still
        XCTAssertEqual(mixer.frame.width, mixerWidth, accuracy: 1, "the mixer stopped")
        assertTheWindow(in: app, isStill: roomForTheMixer)
        assertTheRigChoiceIsWhole(in: app)

        // Act: the sidebar shown beside the mixer, its divider dragged wider
        app.buttons["Show Sidebar"].firstMatch.click()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.satisfies(within: 5) { $0.isHittable }, "the sidebar shown")
        XCTAssertTrue(
            eventually(within: 5, for: "the room for the sidebar") {
                window.frame.width > roomForTheMixer.width
            },
            "the window grown for the sidebar")
        let roomForBoth = window.frame
        let steps = app.groups["Steps"].frame.minX
        drag(dividerAt: sidebar.frame.maxX - 2, by: 80, in: app)

        // Assert: stopped at the player's floor, the window held still
        XCTAssertEqual(app.groups["Steps"].frame.minX, steps, accuracy: 1, "the sidebar stopped")
        assertTheWindow(in: app, isStill: roomForBoth)
        assertTheRigChoiceIsWhole(in: app)
        guard screenFrame(of: app).width >= Self.roomForTheMixer + 240 else { return }

        // Act: the sidebar dragged narrower, then the mixer wider
        drag(dividerAt: sidebar.frame.maxX - 2, by: -15, in: app)
        let gave = steps - app.groups["Steps"].frame.minX
        drag(dividerAt: mixer.frame.minX - 1, by: -120, in: app)

        // Assert: the mixer took the room the sidebar gave, no more
        XCTAssertGreaterThan(gave, 1, "the sidebar narrower")
        XCTAssertEqual(mixer.frame.width, mixerWidth + gave, accuracy: 1, "the mixer wider")
        assertTheWindow(in: app, isStill: roomForBoth)
        assertTheRigChoiceIsWhole(in: app)
    }
}

/// What the room for the session's mixer is checked by: where the
/// player's title, its Rig choice and the window lie, and a picture of
/// the window.
extension MixerWindowUITests {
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

    /// The sidebar at its own least width or wider, so its rows' names
    /// show whole: the steps' panel begins past it.
    @MainActor
    private func assertTheSidebarIsWhole(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let width = app.groups["Steps"].frame.minX - app.windows.firstMatch.frame.minX
        XCTAssertGreaterThanOrEqual(
            width, Self.sidebarLeast, "the sidebar \(width) wide", file: file, line: line)
    }

    /// Drags the divider at `x`, halfway down the window, `dx` points
    /// across, as a person does.
    @MainActor
    private func drag(dividerAt x: CGFloat, by dx: CGFloat, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        let divider = window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: x - window.frame.minX, dy: 0))
        divider.click(forDuration: 0.3, thenDragTo: divider.withOffset(CGVector(dx: dx, dy: 0)))
    }

    /// `app`'s window where it was, `frame`, as wide as it was.
    @MainActor
    private func assertTheWindow(
        in app: XCUIApplication, isStill frame: CGRect, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let now = app.windows.firstMatch.frame
        XCTAssertEqual(
            now.minX, frame.minX, accuracy: 1, "the window's left edge held", file: file, line: line
        )
        XCTAssertEqual(
            now.width, frame.width, accuracy: 1, "the window's width held", file: file, line: line)
    }

    /// The sidebar's own least width, `SidebarWidth.least`.
    private static let sidebarLeast: CGFloat = 200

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

}
