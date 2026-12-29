import XCTest

/// The Song menu: what acts on the song the window shows, after Go and
/// before Playback, as Mail's Mailbox comes before Message. Its items,
/// always listed, dim with no song shown. Choose Artwork… asks in a
/// panel; a picture chosen is Undone and Redone from Edit, and a song
/// file without artwork is said so, with another file to choose.
final class SongMenuUITests: UITestCase {
    /// The items a playable song without tab or lyrics offers, and those
    /// it dims: nothing to remove, nothing to import again.
    private static let songsItems = [
        "Rename…", "Choose Artwork…", "Song Tempo…", "Tuning and Capo…",
        "Song Status › Working On", "Add to Setlist › New Setlist with This Song",
        "Import Tab…", "Remove Tab", "Import Lyrics File…", "Remove Lyrics", "Import Again…",
        "Move to Trash…",
    ]

    /// The menu bar holds Song between Go and Playback, and Song its
    /// items in their groups, every separator ("") pinned: the song's own
    /// facts, where it stands, its tab and lyrics files, then the file it
    /// came from and the Trash. On Today, with no song shown, every item
    /// is there and dimmed; a song open, what it can do is offered.
    @MainActor
    func testTheSongMenuFollowsGoAndActsOnTheSongShown() throws {
        // Arrange: on Today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.staticTexts["Today"].appears(within: 10))
        let order = [
            "Rename…", "Choose Artwork…", "Song Tempo…", "Tuning and Capo…", "", "Song Status",
            "Add to Setlist", "", "Import Tab…", "Remove Tab", "Import Lyrics File…",
            "Remove Lyrics", "", "Import Again…", "Move to Trash…",
        ]

        // Act: the menu bar, and the Song menu
        let menus = app.menuBars.menuBarItems.allElementsBoundByIndex.map(\.title)
        let titles = app.titles(inMenu: "Song")

        // Assert
        let go = try XCTUnwrap(menus.firstIndex(of: "Go"), "Go is listed: \(menus)")
        XCTAssertEqual(Array(menus[go...].prefix(3)), ["Go", "Song", "Playback"], "after Go")
        XCTAssertEqual(titles, order, "the Song menu: \(titles.joined(separator: " | "))")

        // Act: no song shown
        let onToday = app.enabledItems(in: "Song", of: Self.songsItems)

        // Assert
        XCTAssertEqual(onToday, [], "dimmed with no song shown")

        // Act: Song A open
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song A opens")
        let withTheSong = app.enabledItems(in: "Song", of: Self.songsItems)

        // Assert
        let dimmed: Set = ["Remove Tab", "Remove Lyrics", "Import Again…"]
        XCTAssertEqual(
            withTheSong, Self.songsItems.filter { !dimmed.contains($0) },
            "offered with the song, but what it has nothing for")
    }

    /// Song › Choose Artwork… asks in a panel naming the song, which
    /// Cancel closes with nothing changed. A picture chosen (by the UI
    /// tests' own command, as a test can't pick a file in the panel) is
    /// undone as Edit › Undo Artwork Change, then redone. A song file
    /// chosen without artwork is said in an alert titled for the file,
    /// audited, whose Choose Another File… opens the panel again.
    @MainActor
    func testChooseArtworkAsksUndoesAndSaysAFileHasNone() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song A opens")

        // Act: Song › Choose Artwork…
        app.menuBars.menuBarItems["Song"].click()
        app.menuBars.menuItems["Choose Artwork…"].click()

        // Assert: the panel, naming the song
        let panel = app.sheets.firstMatch
        XCTAssertTrue(panel.appears(within: 5), "the panel asks")
        XCTAssertTrue(
            Self.text(
                "Choose a picture, or a song file that has artwork, for “Song A”.", in: app
            ).exists, "the panel names the song")
        XCTAssertTrue(panel.buttons["Choose"].exists, "its button says Choose")

        // Act: Cancel
        panel.buttons["Cancel"].click()

        // Assert: nothing to undo
        XCTAssertTrue(panel.disappears(within: 5), "the panel closes")
        XCTAssertNotEqual(Self.undoTitle(in: app), "Undo Artwork Change", "nothing changed")

        // Act: a picture chosen
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["Choose a Picture as the Artwork"].click()

        // Assert
        XCTAssertTrue(
            eventually(within: 10, for: "Edit › Undo Artwork Change") {
                Self.undoTitle(in: app) == "Undo Artwork Change"
            }, "the change offered to Undo")

        // Act: Edit › Undo Artwork Change
        app.menuBars.menuBarItems["Edit"].click()
        app.menuBars.menuItems["undo:"].click()

        // Assert
        XCTAssertTrue(
            eventually(within: 10, for: "Edit › Redo Artwork Change") {
                Self.redoTitle(in: app) == "Redo Artwork Change"
            }, "the change offered to Redo")
        XCTAssertTrue(app.buttons["Play"].exists, "the song still shown")

        // Act: a song file without artwork
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["Choose a Song File Without Artwork as the Artwork"].click()

        // Assert: said, with another file to choose
        XCTAssertTrue(
            app.staticTexts["“No Artwork.flac” Has No Artwork"].appears(within: 10),
            "the alert names the file")
        XCTAssertTrue(
            Self.text("Choose a picture, or a song file that has artwork.", in: app).exists,
            "the alert says what to do")
        XCTAssertTrue(app.buttons["Cancel"].exists, "Cancel offered")
        try app.auditAccessibility()

        // Act: Choose Another File…
        app.buttons["Choose Another File…"].click()

        // Assert: the panel again
        XCTAssertTrue(panel.buttons["Choose"].appears(within: 5), "the panel opens again")
        panel.buttons["Cancel"].click()
        XCTAssertTrue(panel.disappears(within: 5), "the panel closes again")
    }

    /// Edit › Undo's title, read with Edit open.
    @MainActor
    private static func undoTitle(in app: XCUIApplication) -> String {
        editItemTitle("undo:", in: app)
    }

    /// Edit › Redo's title, read with Edit open.
    @MainActor
    private static func redoTitle(in app: XCUIApplication) -> String {
        editItemTitle("redo:", in: app)
    }

    @MainActor
    private static func editItemTitle(_ identifier: String, in app: XCUIApplication) -> String {
        app.menuBars.menuBarItems["Edit"].click()
        let title = app.menuBars.menuItems[identifier].title
        app.typeKey(.escape, modifierFlags: [])
        return title
    }

    /// Static text reading `words`, as its label or its value.
    @MainActor
    private static func text(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", words, words))
            .firstMatch
    }
}
