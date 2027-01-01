import XCTest

/// The session's window's dividers beside the player: each stops at the
/// player's floor as it's dragged, and never resizes the window.
final class MixerDividerUITests: UITestCase {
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

/// How a divider is dragged, and the window checked still.
extension MixerDividerUITests {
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
}
