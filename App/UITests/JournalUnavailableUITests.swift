import XCTest

/// The journal screen: what every window and Settings show while the
/// journal isn't open, a sentence with Try Again, and nothing of a journal
/// in the menu bar. The rule of when it shows is `JournalStateTests`'; this
/// checks the app's glue into it: the host's state reaching each scene,
/// Try Again, and a failed save closing the journal (`Journal.onClose`).
final class JournalUnavailableUITests: UITestCase {
    /// Also checks that Settings shows the screen too, and that File has no
    /// Who's Practicing while the journal is shut.
    @MainActor
    func testAJournalThatCantOpenShowsTheJournalScreenEverywhere() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journalWontOpen = true

        // Act
        let app = library.launch()

        // Assert: the window
        let title = Self.text("Can't Open Your Practice History", in: app)
        XCTAssertTrue(title.appears(within: 10), "the window says the journal couldn't open")
        XCTAssertTrue(app.buttons["Try Again"].exists, "the window offers Try Again")
        XCTAssertFalse(app.outlines["Songs"].exists, "the window shows nothing of the library")
        try app.auditAccessibility()

        // Assert: the menu bar
        app.menuBars.menuBarItems["File"].click()
        XCTAssertTrue(app.menuItems["New Window"].appears(within: 5), "the File menu opens")
        XCTAssertFalse(app.menuItems["Who's Practicing"].exists, "File has no people to choose")
        app.typeKey(.escape, modifierFlags: [])

        // Act: Settings
        app.typeKey(",", modifierFlags: .command)

        // Assert: Settings
        let settings = app.windows["com_apple_SwiftUI_Settings_window"]
        XCTAssertTrue(
            Self.text("Can't Open Your Practice History", in: settings).appears(within: 10),
            "Settings says the journal couldn't open")
        XCTAssertFalse(settings.toolbars.buttons["People"].exists, "Settings shows no people")
    }

    /// The only check that a failed save closes the journal in every
    /// window (the host's `onClose`), and that Try Again opens it afresh:
    /// the launch's first save, adding the first person, fails as on a
    /// full disk. `JournalSaveFailureTests` pins the journal's side.
    @MainActor
    func testASaveThatFailsClosesTheJournalUntilTryAgain() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journalSaveFails = true

        // Act
        let app = library.launch()

        // Assert: closed
        let title = Self.text("Your Last Change Wasn't Saved", in: app)
        XCTAssertTrue(title.appears(within: 10), "the window says the save failed")
        try app.auditAccessibility()

        // Act: Try Again, by its key
        app.typeKey(.return, modifierFlags: [])

        // Assert: open again, its saves going through
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the window opens on the library")
        XCTAssertTrue(title.disappears(within: 5), "the journal screen goes")
    }

    /// The text `words` in `element`, by its label or its value, as macOS
    /// gives a text either.
    @MainActor
    private static func text(_ words: String, in element: XCUIElement) -> XCUIElement {
        element.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch
    }
}
