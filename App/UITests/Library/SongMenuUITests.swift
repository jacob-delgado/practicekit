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
    /// shows in the song's row, and Edit › Undo puts the row back as it
    /// was, offering Redo. Undo is read by what it does: XCTest reads its
    /// title as "Undo" whatever AppKit draws ("Undo Artwork Change",
    /// macOS 27.3). A song file chosen without artwork is said in an
    /// alert titled for the file, audited, whose Choose Another File…
    /// opens the panel again.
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
        XCTAssertFalse(Self.isEditItemEnabled("undo:", in: app), "nothing to undo")
        let songs = app.outlines["Songs"]
        let before = try XCTUnwrap(ListPicture(of: songs), "the songs' list pictured")

        // Act: a picture chosen
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["Choose a Picture as the Artwork"].click()

        // Assert: in the song's row, and offered to Undo
        XCTAssertTrue(
            eventually(within: 10, for: "the picture in Song A's row") {
                (ListPicture(of: songs)?.pointsChanged(since: before) ?? 0) > 100
            }, "the picture shows in the song's row")
        XCTAssertTrue(Self.isEditItemEnabled("undo:", in: app), "the change offered to Undo")

        // Act: Edit › Undo Artwork Change
        app.menuBars.menuBarItems["Edit"].click()
        app.menuBars.menuItems["undo:"].click()

        // Assert: the row as it was, and Redo offered
        XCTAssertTrue(
            eventually(within: 10, for: "Song A's row as it was") {
                (ListPicture(of: songs)?.pointsChanged(since: before) ?? .infinity) < 4
            }, "Undo puts back the artwork the song had")
        XCTAssertTrue(Self.isEditItemEnabled("redo:", in: app), "the change offered to Redo")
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

    /// Whether Edit's item `identifier` can be chosen, read with Edit
    /// open.
    @MainActor
    private static func isEditItemEnabled(_ identifier: String, in app: XCUIApplication) -> Bool {
        app.menuBars.menuBarItems["Edit"].click()
        let isEnabled = app.menuBars.menuItems[identifier].isEnabled
        app.typeKey(.escape, modifierFlags: [])
        return isEnabled
    }

    /// Static text reading `words`, as its label or its value.
    @MainActor
    private static func text(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", words, words))
            .firstMatch
    }
}

/// A list as XCTest pictures it, to see a song's artwork come and go:
/// artwork is decorative, hidden from VoiceOver, so only its pixels show
/// it.
private struct ListPicture {
    /// Each pixel's color, 0xRRGGBB in sRGB.
    let colors: [UInt32]
    /// Pixels per point.
    let scale: Double

    /// `list` as drawn now; nil when its picture can't be read.
    @MainActor
    init?(of list: XCUIElement) {
        let png = list.screenshot().pngRepresentation
        guard list.frame.width > 0,
            let source = CGImageSourceCreateWithData(png as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let colors = WindowPicture.colors(of: image)
        else { return nil }
        self.colors = colors
        scale = (Double(image.width) / list.frame.width).rounded()
    }

    /// How many square points of the list are drawn otherwise than in
    /// `earlier`: every one when the list's size changed.
    func pointsChanged(since earlier: ListPicture) -> Double {
        guard colors.count == earlier.colors.count, scale > 0 else { return .infinity }
        let changed = zip(colors, earlier.colors).count { $0 != $1 }
        return Double(changed) / (scale * scale)
    }
}
