import XCTest

/// Songs PracticeKit has no details for, as after a fresh start: the
/// notice that names them, and Add Again, which lists them. What Add Again
/// finds in a folder is pinned in the package (`SongFoundAgainTests`,
/// `AddAgainTests`), and the notice's words and steps
/// (`SongsWithoutDetailsTests`); these check the app's glue: the scan
/// handing the notice its songs, the button and File › Add Songs Again
/// calling `LibraryModel.addAgain()`, and the songs listed after, in
/// every window, as each added tells them all (`.libraryChanged`). Stop
/// is pinned in the package alone (`stoppedItOffersTheSongsLeftAgain`):
/// a fixture's songs are added before a click could reach it.
final class AddAgainUITests: UITestCase {
    /// The notice says how many songs aren't listed and passes the audit;
    /// Add Again, clicked in a second window, lists them in both by the
    /// name their mixes give, and both notices go.
    @MainActor
    func testSongsWithoutDetailsAreAddedAgainAndListed() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.songsWithoutDetails = ["Harbor Road", "Night Drive"]

        // Act: launch
        let app = library.launch()

        // Assert: named, not listed
        let notice = app.descendants(matching: .any)["Songs without details"]
        XCTAssertTrue(notice.appears(within: 10), "the notice shows")
        let sentence =
            "Two songs in your library aren't listed: PracticeKit no longer has their details. "
            + "Add Again lists them with their tracks. Their names come back only from mixes "
            + "you exported. Their sections, chords, lyrics, key, tempo, tuning and capo need "
            + "setting up again, and so does each person's setup: mix, speed, the Key you set, "
            + "the click, Match Your Tuner, chord shapes, rigs and tab part."
        XCTAssertTrue(Self.text(sentence, in: notice).exists, "it says how many")
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song A"].exists, "the songs known are listed")
        XCTAssertFalse(songs.staticTexts["Harbor Road"].exists, "a song without details isn't")
        try app.auditAccessibility()

        // Act: Add Again, in a second window
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).appears(within: 10), "a second window")
        let second = app.windows.element(boundBy: 0)
        let secondNotice = second.descendants(matching: .any)["Songs without details"]
        XCTAssertTrue(secondNotice.appears(within: 10), "its notice shows too")
        secondNotice.buttons["Add Again"].click()

        // Assert: listed in the first window too, by their mixes' names,
        // and both notices gone
        let first = app.windows.element(boundBy: 1)
        let firstSongs = first.outlines["Songs"]
        XCTAssertTrue(firstSongs.staticTexts["Harbor Road"].appears(within: 20), "one is listed")
        XCTAssertTrue(firstSongs.staticTexts["Night Drive"].appears(within: 10), "so is the other")
        XCTAssertTrue(
            first.descendants(matching: .any)["Songs without details"].disappears(within: 10),
            "the first window's notice goes once both are listed")
        XCTAssertTrue(
            second.outlines["Songs"].staticTexts["Night Drive"].appears(within: 10), "and here")
        XCTAssertTrue(secondNotice.disappears(within: 10), "so does this window's")
    }

    /// Dismissed, the notice goes, and File › Add Songs Again still lists
    /// the song, as the menu bar holds every command.
    @MainActor
    func testDismissedTheFileMenuStillAddsTheSongAgain() throws {
        // Arrange
        var library = FixtureLibrary(songs: [])
        library.songsWithoutDetails = ["Harbor Road"]
        let app = library.launch()
        let notice = app.descendants(matching: .any)["Songs without details"]
        XCTAssertTrue(notice.appears(within: 10), "the notice shows")

        // Act: Dismiss
        notice.buttons["Dismiss"].click()

        // Assert: gone
        XCTAssertTrue(notice.disappears(within: 5), "Dismiss puts it away")

        // Act: File › Add Songs Again
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Add Songs Again"].click()

        // Assert: listed, and the notice stays away
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Harbor Road"].appears(within: 20), "it is listed")
        XCTAssertFalse(notice.exists, "the notice stays away")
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
