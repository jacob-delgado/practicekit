import XCTest

/// Every screen fits the window, down to the smallest window a 13-inch
/// laptop shows: nothing is laid out under the player bar, nothing spills
/// past the window's edge, and no text is squeezed into a sliver. These are
/// the ways the screens broke before, while every other test still passed.
final class LayoutUITests: XCTestCase {
    /// The sidebar's screens, by their row's name.
    private static let screens = [
        "Play", "Today", "Progress", "Journal", "Import", "Theory and Cards", "Song A",
    ]

    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    func testEveryScreenFitsTheUsualWindow() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act & Assert
        try checkEveryScreen(in: app)
    }

    @MainActor
    func testEveryScreenFitsTheSmallestWindow() throws {
        // Arrange: 90% of 800 by 600 is under the window's minimum, so the
        // window opens at that minimum
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()

        // Act & Assert
        try checkEveryScreen(in: app)
    }

    @MainActor
    private func checkEveryScreen(in app: XCUIApplication) throws {
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 10))
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.exists, "the player bar is on every screen")
        let settings = app.buttons["Settings…"]
        // The pointer to the title bar first: a tooltip left where an earlier
        // test's pointer stopped can sit over the sidebar's foot.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.02)).hover()
        let uncovered = expectation(
            for: NSPredicate(format: "isHittable == true"), evaluatedWith: settings)
        wait(for: [uncovered], timeout: 5)
        XCTAssertLessThanOrEqual(settings.frame.maxY, bar.frame.minY + 1)
        var previous: XCUIElement?
        for screen in Self.screens where sidebar.staticTexts[screen].exists {
            sidebar.staticTexts[screen].click()
            let detail = app.descendants(matching: .any)["Detail"]
            XCTAssertTrue(detail.waitForExistence(timeout: 5), screen)
            // Wait until the last screen's first element has gone, so the
            // checks read this screen and not the one it replaced.
            if let previous {
                let gone = expectation(
                    for: NSPredicate(format: "exists == false"), evaluatedWith: previous)
                wait(for: [gone], timeout: 5)
            }
            sleep(1)
            previous = Self.marker(in: detail)
            XCTAssertLessThanOrEqual(
                detail.frame.maxY, bar.frame.minY + 1, "\(screen) is laid out under the player bar")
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

    /// Every element under `snapshot`, depth first.
    private static func elements(in snapshot: any XCUIElementSnapshot) -> [any XCUIElementSnapshot]
    {
        snapshot.children.flatMap { [$0] + elements(in: $0) }
    }
}
