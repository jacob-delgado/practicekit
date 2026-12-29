import XCTest

/// The journal screen: what every window and Settings show while the
/// journal isn't open, a sentence with Try Again and Show in Finder, and
/// nothing of a journal in the menu bar. The rule of when it shows is
/// `JournalStateTests`', and why the journal didn't open
/// `JournalOpeningTests`'; this checks the app's glue into them: the
/// host's state reaching each scene, the journal kept in the app's folder,
/// Try Again, and a failed save closing the journal (`Journal.onClose`).
final class JournalUnavailableUITests: UITestCase {
    /// A file stands where the journal's folder goes, in the app's folder.
    /// Also checks that Settings shows the screen too, that File has no
    /// Who's Practicing, and that the Song menu's Add to Setlist, Song
    /// Status and Rename… are dimmed, while the journal is shut.
    @MainActor
    func testAJournalThatCantOpenShowsTheJournalScreenEverywhere() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .wontOpen

        // Act
        let app = library.launch()

        // Assert: the window
        let title = Self.text("Can't Open Your Practice History", in: app)
        XCTAssertTrue(title.appears(within: 10), "the window says the journal couldn't open")
        XCTAssertTrue(
            Self.text(
                "Something named “Journal” is in the way of your practice history. Click Show "
                    + "in Finder, drag it to your Desktop, then click Try Again.", in: app
            )
            .exists, "the window says what is in the way")
        XCTAssertTrue(app.buttons["Try Again"].exists, "the window offers Try Again")
        XCTAssertTrue(app.buttons["Show in Finder"].exists, "the window offers Show in Finder")
        XCTAssertFalse(app.outlines["Songs"].exists, "the window shows nothing of the library")
        try app.auditAccessibility()

        // Assert: the menu bar
        app.menuBars.menuBarItems["File"].click()
        XCTAssertTrue(app.menuItems["New Window"].appears(within: 5), "the File menu opens")
        XCTAssertFalse(app.menuItems["Who's Practicing"].exists, "File has no people to choose")
        app.typeKey(.escape, modifierFlags: [])
        let offered = app.enabledItems(
            in: "Song",
            of: [
                "Add to Setlist › New Setlist with This Song", "Song Status › Working On",
                "Rename…",
            ])
        XCTAssertEqual(offered, [], "the Song menu's items are dimmed")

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
    /// Along the way, the only check of the host telling the library's
    /// problems the journal closed and opened: what failed in the closed
    /// journal, adding the person and the test's songs, is neither said
    /// nor asked about at Quit (`JournalProblemsTests` pins the rule).
    @MainActor
    func testASaveThatFailsClosesTheJournalUntilTryAgain() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .saveFails

        // Act
        let app = library.launch()

        // Assert: closed
        let title = Self.text("Your Last Change Wasn't Saved", in: app)
        XCTAssertTrue(title.appears(within: 10), "the window says the save failed")
        try app.auditAccessibility()

        // Act: Try Again, by its key
        app.typeKey(.return, modifierFlags: [])

        // Assert: open again, its saves going through, and nothing of the
        // closed journal said
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the window opens on the library")
        XCTAssertTrue(title.disappears(within: 5), "the journal screen goes")
        XCTAssertFalse(
            app.descendants(matching: .any)["Library problem"].exists,
            "no Try Again is left of the closed journal")

        // Act: Quit
        app.typeKey("q", modifierFlags: .command)

        // Assert: it quits, asking nothing
        XCTAssertTrue(
            eventually(within: 10, for: "the app to quit") { app.state == .notRunning },
            "nothing failed in the journal open now, so Quit asks nothing")
    }

    /// The only check of Start Over's glue (`JournalHost.startNewJournal`,
    /// into `Journal.startingNew`, whose rules `SettingAsideTests` pins):
    /// offered once Try Again fails, which the screen says, it asks first,
    /// Escape cancels, and Return, Start Over being the default, opens a
    /// new journal in place of what stood in the way.
    @MainActor
    func testStartOverOnceTryAgainFails() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .wontOpen

        // Act: launch
        let app = library.launch()

        // Assert: not offered before Try Again
        let startNew = app.buttons["Start Over…"]
        let title = Self.text("Can't Open Your Practice History", in: app)
        XCTAssertTrue(title.appears(within: 10), "the window says the journal couldn't open")
        XCTAssertFalse(startNew.exists, "Start Over waits for Try Again")

        // Act: Try Again, by its key
        app.typeKey(.return, modifierFlags: [])

        // Assert: offered, the screen saying Try Again failed
        XCTAssertTrue(startNew.appears(within: 5), "Try Again failed, so a new journal is offered")
        let failed = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Trying again didn't work.",
                "Trying again didn't work.")
        ).firstMatch
        XCTAssertTrue(failed.exists, "the screen says Try Again didn't work")
        try app.auditAccessibility()

        // Act: asked, and Escape
        startNew.click()
        let setAside = app.buttons["Start Over"]
        XCTAssertTrue(setAside.appears(within: 5), "it asks before starting over")
        app.typeKey(.escape, modifierFlags: [])

        // Assert: cancelled
        XCTAssertTrue(setAside.disappears(within: 5), "the question goes")
        XCTAssertTrue(title.exists, "Escape cancels: nothing was set aside")

        // Act: Start Over, the default, by Return
        startNew.click()
        XCTAssertTrue(setAside.appears(within: 5), "it asks again")
        app.typeKey(.return, modifierFlags: [])

        // Assert: a new journal
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the window opens on the library")
        XCTAssertTrue(title.disappears(within: 5), "the journal screen goes")
    }

    /// The text `words` in `element`, by its label or its value, as macOS
    /// gives a text either.
    @MainActor
    private static func text(_ words: String, in element: XCUIElement) -> XCUIElement {
        // The first bound, not `firstMatch`, which misses a title inside a
        // group carrying the same words (EmptyStateView's).
        element.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).element(boundBy: 0)
    }
}
