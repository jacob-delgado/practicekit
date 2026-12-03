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
        XCTAssertTrue(settings.isHittable, "Settings… at the foot of the sidebar is not covered")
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
        let texts = detail.staticTexts.allElementsBoundByIndex
        guard let label = texts.map(\.label).first(where: { $0.count > 3 }) else { return nil }
        return detail.staticTexts[label].firstMatch
    }

    /// Nothing past the screen's left or right edge, and no text much
    /// taller than it is wide (a column squeezed to a word or a letter a
    /// line).
    @MainActor
    private func checkContents(of detail: XCUIElement, named screen: String) {
        let edges = detail.frame.insetBy(dx: -1, dy: 0)
        for element in detail.descendants(matching: .any).allElementsBoundByIndex {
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
}
