import CoreGraphics
import ImageIO
import XCTest

/// The Song menu: what acts on the song the window shows, after Go and
/// before Playback, as Mail's Mailbox comes before Message. Its items,
/// always listed, dim with no song shown, and act on a session's song
/// as on the one chosen. Choose Artwork… asks in a panel; a picture
/// chosen is Undone and Redone from Edit, and a song file without
/// artwork is said so, with another file to choose.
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
    /// is there and dimmed; a song open, what it can do is offered, and
    /// so it is for a session's song, none chosen in the sidebar.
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

        // Act: a session of Song A, from Today, none chosen in the sidebar
        app.outlines["Songs"].staticTexts["Today"].click()
        app.startSession(song: "Song A")
        let inTheSession = app.enabledItems(in: "Song", of: Self.songsItems)

        // Assert: every item acts on the session's song, as Song Tempo… does
        XCTAssertEqual(
            inTheSession, Self.songsItems.filter { !dimmed.contains($0) },
            "offered for the session's song as for the song chosen")
    }

    /// Song › Choose Artwork… asks in a panel naming the song, which
    /// Cancel closes with nothing changed. A picture chosen (by the UI
    /// tests' own command, as a test can't pick a file in the panel)
    /// shows in the song's row, its orange there, Edit › Undo puts the
    /// row back as it was, offering Redo, and Edit › Redo puts the
    /// picture back. Undo and Redo are read by what they do: XCTest reads
    /// their titles as "Undo" and "Redo" whatever AppKit draws ("Undo
    /// Artwork Change", macOS 27.3). A song file chosen without artwork
    /// is said in an alert titled for the file, audited, whose Choose
    /// Another File… opens the panel again.
    @MainActor
    func testChooseArtworkAsksUndoesRedoesAndSaysAFileHasNone() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song A opens")

        // Act: Song › Choose Artwork…
        Self.choose("Choose Artwork…", from: "Song", in: app)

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
        XCTAssertFalse(Self.isEditItemEnabled("undo:", in: app), "nothing to undo")
        let songs = app.outlines["Songs"]
        let row = songs.staticTexts["Song A"]
        let orangeBefore = Self.orangePoints(inRowOf: row, in: songs)

        // Act: a picture chosen
        Self.choose("Choose a Picture as the Artwork", from: "File", in: app)

        // Assert: in the song's row, and offered to Undo
        XCTAssertEqual(orangeBefore, 0, "no orange in Song A's row before")
        XCTAssertTrue(
            eventually(within: 10, for: "the picture in Song A's row") {
                Self.orangePoints(inRowOf: row, in: songs) > 100
            }, "the picture shows in the song's row")
        XCTAssertTrue(Self.isEditItemEnabled("undo:", in: app), "the change offered to Undo")

        // Act: Edit › Undo Artwork Change
        Self.choose("undo:", from: "Edit", in: app)

        // Assert: the row as it was, and Redo offered
        XCTAssertTrue(
            eventually(within: 10, for: "Song A's row as it was") {
                Self.orangePoints(inRowOf: row, in: songs) == 0
            }, "Undo puts back the artwork the song had")
        XCTAssertTrue(Self.isEditItemEnabled("redo:", in: app), "the change offered to Redo")
        XCTAssertTrue(app.buttons["Play"].exists, "the song still shown")

        // Act: Edit › Redo Artwork Change
        Self.choose("redo:", from: "Edit", in: app)

        // Assert: the picture back, and offered to Undo again
        XCTAssertTrue(
            eventually(within: 10, for: "the picture back in Song A's row") {
                Self.orangePoints(inRowOf: row, in: songs) > 100
            }, "Redo puts the picture back")
        XCTAssertTrue(Self.isEditItemEnabled("undo:", in: app), "offered to Undo again")

        // Act: a song file without artwork
        Self.choose("Choose a Song File Without Artwork as the Artwork", from: "File", in: app)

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

    /// Chooses `item` from the menu bar's `menu`.
    @MainActor
    private static func choose(_ item: String, from menu: String, in app: XCUIApplication) {
        app.menuBars.menuBarItems[menu].click()
        app.menuBars.menuItems[item].click()
    }

    /// Whether Edit's item `identifier` can be chosen, read with Edit
    /// open.
    @MainActor
    private static func isEditItemEnabled(_ identifier: String, in app: XCUIApplication) -> Bool {
        app.menuBars.menuBarItems["Edit"].click()
        let isEnabled = app.menuBars.menuItems[identifier].isEnabled
        app.typeKey(.escape, modifierFlags: [])
        return isEnabled
    }

    /// How many square points of the row of `title` in `list` are drawn
    /// in the orange of the picture the UI tests choose as artwork,
    /// (255, 128, 0): artwork is decorative, hidden from VoiceOver, so
    /// only its pixels show it. -1 when the list's picture can't be read.
    @MainActor
    private static func orangePoints(inRowOf title: XCUIElement, in list: XCUIElement) -> Double {
        let png = list.screenshot().pngRepresentation
        guard list.frame.width > 0,
            let source = CGImageSourceCreateWithData(png as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let colors = WindowPicture.colors(of: image)
        else { return -1 }
        let scale = (Double(image.width) / list.frame.width).rounded()
        let top = max(0, Int((title.frame.minY - list.frame.minY - 8) * scale))
        let bottom = min(image.height, Int((title.frame.maxY - list.frame.minY + 8) * scale))
        guard top < bottom else { return -1 }
        let orange = colors[(top * image.width)..<(bottom * image.width)].count { color in
            let (red, green, blue) = (color >> 16, color >> 8 & 0xFF, color & 0xFF)
            return red >= 235 && (100...156).contains(green) && blue <= 40
        }
        return Double(orange) / (scale * scale)
    }

    /// Static text reading `words`, as its label or its value.
    @MainActor
    private static func text(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", words, words))
            .firstMatch
    }
}
