import XCTest

/// Help › Acknowledgments (`AcknowledgmentsWindow`). How the NOTICE and
/// its license texts are read is `AcknowledgmentsTests`'; this checks the
/// app's glue: the Help menu's item, the window reading the app's own
/// Licenses folder, its keys and the audit.
final class AcknowledgmentsUITests: UITestCase {
    /// Help opens a window of its own, last in Help, in a group of its
    /// own, and not in the Window menu, listing each component the
    /// repository's NOTICE lists, the first chosen with its license in
    /// full; the window passes the audit, LAME chosen shows both its
    /// licenses, and ⌘W closes the window.
    @MainActor
    func testHelpListsEachComponentWithItsLicensesInFull() throws {
        // Arrange
        let components = try Self.noticeTitles()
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
        XCTAssertTrue(
            Self.text(containing: "Permission is hereby granted", in: window).appears(within: 5),
            "the first component, Signalsmith Stretch, shows its MIT License in full")
        XCTAssertTrue(window.staticTexts["MIT"].exists, "and names it as an SPDX expression")
        try app.auditAccessibility()

        // Act: LAME, chosen
        sidebar.staticTexts[try XCTUnwrap(components.first { $0.hasPrefix("LAME ") })].click()

        // Assert: both its licenses in full
        XCTAssertTrue(
            Self.text(containing: "GNU LIBRARY GENERAL PUBLIC LICENSE", in: window).appears(
                within: 5),
            "LAME shows the GNU Library General Public License")
        XCTAssertTrue(
            Self.text(containing: "GNU LESSER GENERAL PUBLIC LICENSE", in: window).exists,
            "and the GNU Lesser General Public License beside it")

        // Act: ⌘W
        app.typeKey("w", modifierFlags: .command)

        // Assert
        XCTAssertTrue(window.disappears(within: 5), "⌘W closes Acknowledgments")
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

    @MainActor
    private static func text(containing words: String, in window: XCUIElement) -> XCUIElement {
        window.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)
        ).firstMatch
    }
}
