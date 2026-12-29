import XCTest

/// The Song menu: what acts on the song the window shows, after Go and
/// before Playback, as Mail's Mailbox comes before Message. Its items,
/// always listed, dim with no song shown.
final class SongMenuUITests: UITestCase {
    /// The items a playable song without tab or lyrics offers, and those
    /// it dims: nothing to remove, nothing to import again.
    private static let songsItems = [
        "Rename…", "Song Tempo…", "Tuning and Capo…", "Song Status › Working On", "Add to Setlist › New Setlist with This Song",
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
            "Rename…", "Song Tempo…", "Tuning and Capo…", "", "Song Status",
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
}
