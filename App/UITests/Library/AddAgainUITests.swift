import XCTest

/// Songs PracticeKit has no details for, as after a fresh start: the
/// notice that names them, and Add Again, which lists them. What Add Again
/// finds in a folder is pinned in the package (`SongFoundAgainTests`,
/// `AddAgainTests`), and the notice's words and steps
/// (`SongsWithoutDetailsTests`); these check the app's glue: the scan
/// handing the notice its songs, the button and File › Add Songs Again
/// calling `LibraryModel.addAgain()`, and the songs listed after.
final class AddAgainUITests: UITestCase {
    /// The notice says how many songs aren't listed and passes the audit;
    /// Add Again lists them by the name their mixes give, and the notice
    /// goes.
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
            "PracticeKit has no details for 2 songs in your library, so they aren't listed. "
            + "Click Add Again to list them."
        XCTAssertTrue(Self.text(sentence, in: notice).exists, "it says how many")
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song A"].exists, "the songs known are listed")
        XCTAssertFalse(songs.staticTexts["Harbor Road"].exists, "a song without details isn't")
        try app.auditAccessibility()

        // Act: Add Again
        notice.buttons["Add Again"].click()

        // Assert: listed, by their mixes' names, and the notice gone
        XCTAssertTrue(songs.staticTexts["Harbor Road"].appears(within: 20), "one is listed")
        XCTAssertTrue(songs.staticTexts["Night Drive"].appears(within: 10), "so is the other")
        XCTAssertTrue(notice.disappears(within: 10), "the notice goes once both are listed")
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
