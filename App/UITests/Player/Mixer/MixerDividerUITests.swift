import XCTest

/// The session's window's dividers beside the player: each stops at the
/// player's floor as it's dragged, and never resizes the window.
final class MixerDividerUITests: UITestCase {
    /// The mixer's divider dragged narrower moves it, and dragged wider
    /// stops it where the player keeps its floor, never resizing the
    /// window. Closed after a drag, the mixer gives the window back, and
    /// opened again it comes back at the width it was dragged to, the
    /// window grown for that width: the glue into the mixer's limit
    /// (`ColumnWidths`, read by `MixerColumn`) and into what the room
    /// counts (`RoomCount`), whose rules `SidebarHoldTests` and
    /// `RoomCountTests` pin.
    @MainActor
    func testTheMixersDividerStopsAtThePlayersFloorAndOpensAgainWhereLeft() throws {
        // Arrange: Song Parts' step in the smallest window, the mixer shown
        let app = FixtureLibrary(songs: ["Song Parts"], screen: "800x600").launch()
        app.startSession(song: "Song Parts")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        let window = app.windows.firstMatch
        let beforeTheMixer = window.frame
        let mixer = openTheMixer(in: app)
        let room = window.frame
        let opened = mixer.frame.width

        // Act: dragged narrower, then wider
        drag(dividerAt: mixer.frame.minX - 1, halfwayDown: mixer, by: 20, in: app)
        let narrower = mixer.frame.width
        drag(dividerAt: mixer.frame.minX - 1, halfwayDown: mixer, by: -120, in: app)

        // Assert: it moved, then stopped at the player's floor, the window
        // held still
        XCTAssertLessThan(narrower, opened - 10, "the drag narrower moved the mixer")
        assertThePlayerIsAtItsFloor(in: app)
        assertTheWindow(in: app, isStill: room)
        assertTheRigChoiceIsWhole(in: app)

        // Act: dragged narrower, then closed
        drag(dividerAt: mixer.frame.minX - 1, halfwayDown: mixer, by: 20, in: app)
        let dragged = mixer.frame.width
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: the window given back
        XCTAssertLessThan(dragged, opened - 10, "the mixer narrower")
        XCTAssertTrue(app.switches["No guitar"].disappears(within: 5), "the mixer closed")
        assertTheWindowIsBack(at: beforeTheMixer, in: app)

        // Act: opened again
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: at the width it was dragged to, the window grown for it
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown again")
        XCTAssertTrue(
            eventually(within: 5, for: "the mixer's width") {
                abs(window.frame.width - (Self.stepsAndPlayersFloor + dragged)) < 1
            },
            "the window \(window.frame.width) wide for the mixer at \(dragged)")
        XCTAssertEqual(mixer.frame.width, dragged, accuracy: 1, "the mixer as it was left")
        assertThePlayerIsAtItsFloor(in: app)
    }

    /// The sidebar shown beside the mixer: its divider dragged narrower
    /// moves it, and dragged wider stops it where the player keeps its
    /// floor, never resizing the window; the room it gives, the mixer
    /// then takes, no more. The mixer at its least first, so the window
    /// holds both on CI's 1024-point screen too: 1020 points.
    @MainActor
    func testTheSidebarsDividerBesideTheMixerStopsAtThePlayersFloor() throws {
        // Arrange: Song Parts' step in the smallest window, the mixer shown
        // at its least, then the sidebar beside it
        let app = FixtureLibrary(songs: ["Song Parts"], screen: "800x600").launch()
        app.startSession(song: "Song Parts")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        let window = app.windows.firstMatch
        let mixer = openTheMixer(in: app)
        drag(dividerAt: mixer.frame.minX - 1, halfwayDown: mixer, by: 50, in: app)
        XCTAssertEqual(mixer.frame.width, Self.mixersLeast, accuracy: 1, "the mixer at its least")
        let roomForTheMixer = window.frame
        app.buttons["Show Sidebar"].firstMatch.click()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.satisfies(within: 5) { $0.isHittable }, "the sidebar shown")
        XCTAssertTrue(
            eventually(within: 5, for: "the room for the sidebar") {
                window.frame.width > roomForTheMixer.width
            },
            "the window grown for the sidebar")
        let roomForBoth = window.frame
        let steps = app.groups["Steps"]
        let shown = steps.frame.minX

        // Act: dragged narrower, then wider
        drag(dividerAt: sidebar.frame.maxX - 2, halfwayDown: window, by: -15, in: app)
        let narrower = steps.frame.minX
        drag(dividerAt: sidebar.frame.maxX - 2, halfwayDown: window, by: 120, in: app)

        // Assert: it moved, then stopped at the player's floor, whole, the
        // window held still
        XCTAssertLessThan(narrower, shown - 10, "the drag narrower moved the sidebar")
        assertThePlayerIsAtItsFloor(in: app)
        assertTheSidebarIsWhole(in: app)
        assertTheWindow(in: app, isStill: roomForBoth)
        assertTheRigChoiceIsWhole(in: app)

        // Act: the sidebar dragged narrower, then the mixer wider
        let wide = steps.frame.minX
        drag(dividerAt: sidebar.frame.maxX - 2, halfwayDown: window, by: -15, in: app)
        let gave = wide - steps.frame.minX
        drag(dividerAt: mixer.frame.minX - 1, halfwayDown: mixer, by: -120, in: app)

        // Assert: the mixer took the room the sidebar gave, no more
        XCTAssertGreaterThan(gave, 10, "the sidebar narrower")
        XCTAssertEqual(
            mixer.frame.width, Self.mixersLeast + gave, accuracy: 1, "the mixer wider by as much")
        assertThePlayerIsAtItsFloor(in: app)
        assertTheWindow(in: app, isStill: roomForBoth)
        assertTheRigChoiceIsWhole(in: app)
    }

    /// In Focus the steps are narrower, 200 points: the smallest window
    /// holds them, the player at its floor and the mixer as it opens
    /// without growing, and the mixer's divider dragged narrower moves
    /// it, and wider stops it where the player keeps its floor beside
    /// them, not beside the steps' usual 300, the window held still.
    @MainActor
    func testInFocusTheMixersDividerStopsAtThePlayersFloor() throws {
        // Arrange: Song Parts' step in the smallest window, in Focus
        let app = FixtureLibrary(songs: ["Song Parts"], screen: "800x600").launch()
        app.startSession(song: "Song Parts")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        app.groups["PlayerBar"].buttons["Focus"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Leave Focus"].appears(within: 5), "Focus")
        let window = app.windows.firstMatch
        let smallest = window.frame

        // Act: the mixer shown
        app.typeKey("i", modifierFlags: [.option, .command])

        // Assert: room for it in the window as it was
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown")
        XCTAssertTrue(
            window.keeps(for: 1) { abs($0.frame.width - smallest.width) < 1 },
            "the window \(window.frame.width) wide, not \(smallest.width)")

        // Act: the mixer's divider dragged narrower, then wider
        let mixer = mixer(in: app)
        let opened = mixer.frame.width
        drag(dividerAt: mixer.frame.minX - 1, halfwayDown: mixer, by: 20, in: app)
        let narrower = mixer.frame.width
        drag(dividerAt: mixer.frame.minX - 1, halfwayDown: mixer, by: -120, in: app)

        // Assert: it moved, then stopped where the player keeps its floor
        // beside Focus's steps, the sidebar away; the window held still
        XCTAssertLessThan(narrower, opened - 10, "the drag narrower moved the mixer")
        XCTAssertEqual(
            mixer.frame.width, smallest.width - Self.focusStepsAndPlayersFloor, accuracy: 1,
            "the mixer stopped where the player keeps its floor")
        assertTheWindow(in: app, isStill: smallest)
        assertTheRigChoiceIsWhole(in: app)
    }
}

/// How a divider is dragged, and what it's checked by: the player at its
/// floor, and the window still.
extension MixerDividerUITests {
    /// The steps' panel and its divider, and the player at its floor.
    private static let stepsAndPlayersFloor = 541.0
    /// The same in Focus, the steps 200 points wide.
    private static let focusStepsAndPlayersFloor = 441.0
    /// The player's floor beside the steps, `PlayerView.minimumWidth`.
    private static let playersFloor = 240.0
    /// The mixer's least, `MixerInspector.minimumWidth`.
    private static let mixersLeast = 260.0

    /// Opens the session's mixer in `app`, and waits for the window's room
    /// for it, where the steps are the usual 300: the mixer.
    @MainActor
    private func openTheMixer(in app: XCUIApplication) -> XCUIElement {
        app.typeKey("i", modifierFlags: [.option, .command])
        XCTAssertTrue(app.switches["No guitar"].appears(within: 5), "the mixer shown")
        XCTAssertTrue(
            eventually(within: 5, for: "the room") {
                app.windows.firstMatch.frame.width >= Self.roomForTheMixer - 1
            },
            "the window grown for the mixer")
        return mixer(in: app)
    }

    /// The player between the steps' panel, past its divider, and the
    /// mixer at its floor: a divider dragged wider stopped where it would
    /// have squeezed it, and no sooner.
    @MainActor
    private func assertThePlayerIsAtItsFloor(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let panel = app.groups["Steps"].frame.maxX + Self.stepsMargin
        let mixer = mixer(in: app).frame
        let player = mixer.minX - panel - 1
        XCTAssertEqual(
            player, Self.playersFloor, accuracy: 1,
            "the player \(player) wide, from \(panel) to the mixer \(mixer.width) wide, in "
                + "\(app.windows.firstMatch.frame)", file: file, line: line)
    }

    /// Drags the divider at `x`, halfway down `column`, what it edges,
    /// `dx` points across, as a person does: the mixer, whose divider
    /// runs only beside the player (in Focus the step's card spans the
    /// window above them), or the window, as the sidebar's runs.
    @MainActor
    private func drag(
        dividerAt x: CGFloat, halfwayDown column: XCUIElement, by dx: CGFloat,
        in app: XCUIApplication
    ) {
        let window = app.windows.firstMatch.frame
        let divider = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: x - window.minX, dy: column.frame.midY - window.minY))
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
}
