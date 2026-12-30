import XCTest

/// Help › Acknowledgments (`AcknowledgmentsWindow`). How the NOTICE and
/// its license texts are read is `AcknowledgmentsTests`'; this checks the
/// app's glue: the Help menu's item, the window reading the app's own
/// Licenses folder, its keys and the audit.
final class AcknowledgmentsUITests: UITestCase {
    /// Help opens a window of its own, last in Help, in a group of its
    /// own, and not in the Window menu, listing each component the repository's NOTICE lists, the
    /// first chosen with its license named and in full; the window passes
    /// the audit. The arrow keys choose LAME, whose two licenses show; Tab
    /// reaches the texts, Page Down pages through them, Edit › Find…
    /// finds in them, and ⌘W closes the window.
    @MainActor
    func testHelpListsEachComponentWithItsLicensesInFull() throws {
        // Arrange
        let components = try Self.noticeTitles()
        let lame = try XCTUnwrap(components.firstIndex { $0.hasPrefix("LAME ") })
        let app = FixtureLibrary(songs: []).launch()
        XCTAssertTrue(app.staticTexts["Today"].appears(within: 10), "the main window opens")
        let windowMenu = app.menuBars.menuBarItems["Window"]
        windowMenu.click()
        XCTAssertTrue(windowMenu.menuItems["Minimize"].appears(within: 5), "the Window menu open")
        XCTAssertFalse(windowMenu.menuItems["Acknowledgments"].exists, "only in Help")
        app.typeKey(.escape, modifierFlags: [])

        // Act: Help › Acknowledgments
        let help = app.menuBars.menuBarItems["Help"]
        help.click()
        let items = help.menuItems.allElementsBoundByIndex.map(\.title)
        help.menuItems["Acknowledgments"].click()

        // Assert: every component, the first chosen, its license in full
        XCTAssertEqual(items.suffix(2), ["", "Acknowledgments"], "last in Help, after a line")
        let window = app.windows["Acknowledgments"]
        XCTAssertTrue(window.appears(within: 5), "Help opens Acknowledgments")
        let sidebar = window.outlines.firstMatch
        XCTAssertTrue(sidebar.appears(within: 5), "the components are listed in a sidebar")
        XCTAssertEqual(
            components.filter { !sidebar.staticTexts[$0].exists }, [],
            "it lists each component the NOTICE lists")
        let texts = window.textViews.firstMatch
        XCTAssertTrue(
            texts.satisfies(within: 5) { Self.holds("Permission is hereby granted", $0) },
            "the first component, Signalsmith Stretch, shows its MIT License in full")
        XCTAssertTrue(window.staticTexts["MIT"].exists, "and names it as an SPDX expression")
        try app.auditAccessibility()

        // Act: LAME, chosen with the arrow keys
        for _ in 0..<lame { app.typeKey(.downArrow, modifierFlags: []) }

        // Assert: both its licenses in full
        XCTAssertTrue(
            texts.satisfies(within: 5) { Self.holds("GNU LIBRARY GENERAL PUBLIC LICENSE", $0) },
            "LAME shows the GNU Library General Public License")
        XCTAssertTrue(
            Self.holds("GNU LESSER GENERAL PUBLIC LICENSE", texts),
            "and the GNU Lesser General Public License after it")

        // Act: Tab to the texts
        app.typeKey(.tab, modifierFlags: [])

        // Assert: the keys in them
        XCTAssertTrue(texts.satisfies(within: 5) { $0.hasKeyboardFocus }, "Tab reaches the texts")

        // Act: Page Down
        let top = texts.frame.minY
        app.typeKey(.pageDown, modifierFlags: [])

        // Assert: a page on
        XCTAssertTrue(
            texts.satisfies(within: 5) { $0.frame.minY < top }, "Page Down pages through them")

        // Act: Edit › Find…
        app.typeKey("f", modifierFlags: .command)

        // Assert: the find bar, its field taking the keys
        let find = window.searchFields.firstMatch
        XCTAssertTrue(find.appears(within: 5), "⌘F shows the find bar over the texts")
        XCTAssertTrue(find.satisfies(within: 5) { $0.hasKeyboardFocus }, "with the keys in it")

        // Act: ⌘W
        app.typeKey("w", modifierFlags: .command)

        // Assert
        XCTAssertTrue(window.disappears(within: 5), "⌘W closes Acknowledgments")
    }

    /// Edit › Find… opens the find bar from the list, where the keys are
    /// as the window opens; and Edit › Find holds Find Next and Find
    /// Previous, which step through the texts' matches there and are
    /// dimmed in the main window, where nothing in front has matches.
    @MainActor
    func testFindWorksFromTheListAndStepsThroughMatches() throws {
        // Arrange
        let app = FixtureLibrary(songs: []).launch()
        XCTAssertTrue(app.staticTexts["Today"].appears(within: 10), "the main window opens")
        let steps = ["Find › Find Next", "Find › Find Previous"]
        let inTheMainWindow = app.enabledItems(in: "Edit", of: steps)
        let window = Self.openAcknowledgments(in: app)
        XCTAssertTrue(
            window.outlines.firstMatch.satisfies(within: 5) { $0.hasKeyboardFocus },
            "the keys in the list as the window opens")

        // Act: Edit › Find… from the list
        app.typeKey("f", modifierFlags: .command)

        // Assert: the find bar, its field taking the keys
        let find = window.searchFields.firstMatch
        XCTAssertTrue(find.appears(within: 5), "⌘F from the list shows the find bar")
        XCTAssertTrue(find.satisfies(within: 5) { $0.hasKeyboardFocus }, "with the keys in it")

        // Act: Edit › Find, the texts in front
        let inTheTexts = app.enabledItems(in: "Edit", of: steps)

        // Assert
        XCTAssertEqual(
            inTheMainWindow, [], "Find Next and Find Previous dimmed in the main window")
        XCTAssertEqual(inTheTexts, steps, "Find Next and Find Previous step through the texts")
    }

    /// The texts keep the keys as the sidebar is hidden and shown again:
    /// the list takes them only as the window opens.
    @MainActor
    func testTheTextsKeepTheKeysAsTheSidebarComesBack() throws {
        // Arrange
        let app = FixtureLibrary(songs: []).launch()
        XCTAssertTrue(app.staticTexts["Today"].appears(within: 10), "the main window opens")
        let window = Self.openAcknowledgments(in: app)
        let sidebar = window.outlines.firstMatch
        let texts = window.textViews.firstMatch
        XCTAssertTrue(sidebar.satisfies(within: 5) { $0.hasKeyboardFocus }, "the keys in the list")
        app.typeKey(.tab, modifierFlags: [])
        XCTAssertTrue(texts.satisfies(within: 5) { $0.hasKeyboardFocus }, "Tab reaches the texts")

        // Act: hide the sidebar, then show it
        window.buttons["Hide Sidebar"].firstMatch.click()
        let show = window.buttons["Show Sidebar"].firstMatch
        XCTAssertTrue(
            eventually(within: 5, for: "the sidebar to go") {
                !sidebar.exists || !sidebar.isHittable
            }, "the sidebar hidden")
        XCTAssertTrue(show.satisfies(within: 5) { $0.isHittable }, "Show Sidebar in reach")
        show.click()

        // Assert: the keys still in the texts
        XCTAssertTrue(sidebar.satisfies(within: 5) { $0.isHittable }, "the sidebar shown again")
        XCTAssertFalse(
            sidebar.satisfies(within: 2) { $0.hasKeyboardFocus },
            "the sidebar takes no keys from the texts as it comes back")
        XCTAssertTrue(texts.hasKeyboardFocus, "the keys still in the texts")
    }

    /// Help › Acknowledgments, opened, and its window.
    @MainActor
    private static func openAcknowledgments(in app: XCUIApplication) -> XCUIElement {
        let help = app.menuBars.menuBarItems["Help"]
        help.click()
        help.menuItems["Acknowledgments"].click()
        let window = app.windows["Acknowledgments"]
        XCTAssertTrue(window.appears(within: 5), "Help opens Acknowledgments")
        return window
    }

    /// The title of each component the repository's NOTICE lists, as the
    /// window names it: its first line, without the bullet or the note in
    /// parentheses.
    private static func noticeTitles(file: StaticString = #filePath) throws -> [String] {
        let notice = URL(filePath: "\(file)").deletingLastPathComponent()
            .appending(path: "../../NOTICE").standardizedFileURL
        return try String(contentsOf: notice, encoding: .utf8)
            .split(separator: "\n")
            .filter { $0.hasPrefix("- ") }
            .map { line in
                String(
                    line.dropFirst(2).components(separatedBy: " (").first
                        ?? String(line.dropFirst(2)))
            }
    }

    /// Whether `texts` holds `words`.
    @MainActor
    private static func holds(_ words: String, _ texts: XCUIElement) -> Bool {
        (texts.value as? String)?.contains(words) == true
    }
}
