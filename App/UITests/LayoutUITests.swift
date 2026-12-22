import XCTest

/// Every screen fits the window, down to the smallest window a 13-inch
/// laptop shows: nothing is laid out under the player bar, nothing spills
/// past the window's edge, and no text is squeezed into a sliver. These are
/// the ways the screens broke before, while every other test still passed.
final class LayoutUITests: UITestCase {
    /// The sidebar's screens, by their row's name.
    private static let screens = [
        "Play", "Today", "Progress", "Journal", "Import", "Theory and Cards", "Song A",
    ]

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    /// A window opens at its first size, whatever the launch before left:
    /// AppKit keeps a window's frame in the app's settings and opens the
    /// next window at it, so each launch but a relaunch forgets it
    /// (`UITestLayouts`). Without that, a test laid out for a small screen
    /// checked a window a wider test had left.
    @MainActor
    func testAWindowOpensAtItsFirstSizeWhateverTheLaunchBeforeLeft() {
        // Arrange: a launch laid out for a big screen leaves a wide window
        let wide = FixtureLibrary(songs: ["Song A"], screen: "1600x1000").launch()
        XCTAssertTrue(wide.outlines["Songs"].appears(within: 10), "the first launch's window opens")
        XCTAssertGreaterThan(
            wide.windows.firstMatch.frame.width, 900, "the first launch's window is wide")
        wide.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(
            eventually(within: 10, for: "the app to quit") { wide.state == .notRunning },
            "the first launch quits")

        // Act
        let small = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()

        // Assert
        XCTAssertTrue(small.outlines["Songs"].appears(within: 10), "the next launch's window opens")
        XCTAssertLessThanOrEqual(
            small.windows.firstMatch.frame.width, 800,
            "the window opens at its first size for the small screen, not the last launch's")
    }

    /// Along the way, the bar's line with no song open reads in whole
    /// words, never cut mid-sentence.
    @MainActor
    func testEveryScreenFitsTheUsualWindow() throws {
        // Act: launched, no song open
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Assert: the bar says what to do in the words that fit, not
        // "Choose a song in the sidebar to…"
        let idle = app.groups["PlayerBar"].descendants(matching: .any).matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "Choose a song in the sidebar.",
                "Choose a song in the sidebar.")
        ).firstMatch
        XCTAssertTrue(idle.appears(within: 10), "the bar's line with no song, whole")

        // Act & Assert: every screen
        try checkEveryScreen(in: app)
    }

    /// Along the way, with Song A open last, the bar's position, shown
    /// alone where the position and length don't both fit, still says the
    /// length to VoiceOver.
    @MainActor
    func testEveryScreenFitsTheSmallestWindow() throws {
        // Arrange: 90% of 800 by 600 is under the window's minimum, so the
        // window opens at that minimum
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()

        // Act & Assert
        try checkEveryScreen(in: app)

        // Assert: the position with the length, Song A open
        let position = app.groups["PlayerBar"].descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "0:00 of ", "0:00 of ")
        ).firstMatch
        XCTAssertTrue(position.appears(within: 5), "the bar's position says the song's length")
    }

    @MainActor
    func testEveryScreenFitsTheSmallestWindowWithTheRigOn() throws {
        // Arrange: the bar at its fullest, the rig's controls in it
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()
        let play = app.outlines["Songs"].staticTexts["Play"]
        XCTAssertTrue(play.appears(within: 10))
        // The window settles at its minimum size before the click lands.
        XCTAssertTrue(play.satisfies(within: 5) { $0.isHittable })
        play.click()
        app.buttons["Turn Amp On"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Turn Amp Off"].appears(within: 5))

        // Act & Assert
        try checkEveryScreen(in: app)
    }

    @MainActor
    private func checkEveryScreen(in app: XCUIApplication) throws {
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.appears(within: 10))
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.exists, "the player bar is on every screen")
        let settings = app.buttons["Settings…"]
        // The pointer to the title bar first: a tooltip left where an earlier
        // test's pointer stopped can sit over the sidebar's foot.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.02)).hover()
        XCTAssertTrue(settings.satisfies(within: 5) { $0.isHittable })
        XCTAssertLessThanOrEqual(settings.frame.maxY, bar.frame.minY + 1)
        checkBar(bar, in: app.windows.firstMatch.frame)
        var previous: XCUIElement?
        for screen in Self.screens where sidebar.staticTexts[screen].exists {
            sidebar.staticTexts[screen].click()
            let detail = app.descendants(matching: .any)["Detail"]
            XCTAssertTrue(detail.appears(within: 5), screen)
            // Wait until the last screen's first element has gone, so the
            // checks read this screen and not the one it replaced.
            if let previous {
                XCTAssertTrue(previous.disappears(within: 5))
            }
            // A second for what a screen reads as it shows (the journal's
            // days, the progress figures) to arrive: the checks measure what
            // it lays out, and no screen says its reads are done.
            sleep(1)
            previous = Self.marker(in: detail)
            XCTAssertLessThanOrEqual(
                detail.frame.maxY, bar.frame.minY + 1, "\(screen) is laid out under the player bar")
            // The screen itself inside the window: a screen wider than the
            // window pushes the whole split view, sidebar too, past its edge.
            let window = app.windows.firstMatch.frame.insetBy(dx: -1, dy: 0)
            XCTAssertTrue(
                detail.frame.minX >= window.minX && detail.frame.maxX <= window.maxX,
                "\(screen) is wider than the window (\(detail.frame) in \(window)); widest: "
                    + Self.widest(in: detail))
            checkContents(of: detail, named: screen)
        }
    }

    /// An element only this screen shows: its first text with words in it.
    @MainActor
    private static func marker(in detail: XCUIElement) -> XCUIElement? {
        guard let snapshot = try? detail.snapshot(),
            let label = Self.elements(in: snapshot)
                .first(where: { $0.elementType == .staticText && $0.label.count > 3 })?.label
        else { return nil }
        return detail.staticTexts[label].firstMatch
    }

    /// Nothing past the screen's left or right edge, and no text much
    /// taller than it is wide (a column squeezed to a word or a letter a
    /// line). Read from one snapshot of the screen: asking for each
    /// element's frame and label one by one took minutes on a screen of
    /// knobs and pedals.
    @MainActor
    private func checkContents(of detail: XCUIElement, named screen: String) {
        guard let snapshot = try? detail.snapshot() else {
            return XCTFail("\(screen) could not be read")
        }
        let edges = snapshot.frame.insetBy(dx: -1, dy: 0)
        for element in Self.elements(in: snapshot) {
            let frame = element.frame
            guard frame.width > 0, frame.height > 0 else { continue }
            let name = "\(screen): \(element.elementType) '\(element.label)'"
            XCTAssertTrue(
                frame.minX >= edges.minX && frame.maxX <= edges.maxX,
                "\(name) spills past the window's edge (\(frame))")
            let words = element.label + ((element.value as? String) ?? "")
            if element.elementType == .staticText, !words.isEmpty {
                XCTAssertFalse(
                    frame.height > 60 && frame.height > frame.width * 3,
                    "\(name) is squeezed into a narrow column (\(frame))")
            }
        }
    }

    /// Nothing in the player bar past the window's left or right edge.
    @MainActor
    private func checkBar(_ bar: XCUIElement, in window: CGRect) {
        guard let snapshot = try? bar.snapshot() else {
            return XCTFail("the bar could not be read")
        }
        let edges = window.insetBy(dx: -1, dy: 0)
        for element in Self.elements(in: snapshot) where element.frame.width > 0 {
            XCTAssertTrue(
                element.frame.minX >= edges.minX && element.frame.maxX <= edges.maxX,
                "the bar's \(element.elementType) '\(element.label)' spills past the window (\(element.frame))"
            )
        }
    }

    /// Every element under `snapshot`, depth first.
    @MainActor
    private static func elements(in snapshot: any XCUIElementSnapshot) -> [any XCUIElementSnapshot]
    {
        snapshot.children.flatMap { [$0] + elements(in: $0) }
    }

    /// The widest few elements on a screen, to name what holds it open
    /// when it doesn't fit (a CI run at 1x keeps no screenshots of this).
    /// Read from one snapshot: element by element took over two minutes
    /// on the Theory page, near the test's time allowance.
    @MainActor
    private static func widest(in screen: XCUIElement) -> String {
        guard let snapshot = try? screen.snapshot() else { return "(could not be read)" }
        return elements(in: snapshot)
            .filter { $0.frame.width > 200 }
            .sorted { $0.frame.width > $1.frame.width }
            .prefix(4)
            .map { "\($0.label.isEmpty ? $0.identifier : $0.label) \(Int($0.frame.width))" }
            .joined(separator: ", ")
    }
}
