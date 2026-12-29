import XCTest

/// Moving a song to the Trash, from Settings › Library, the song's row in
/// the sidebar or Song › Move to Trash… (⌘⌫): asked first alike, saying
/// what goes and what stays, then gone from the window's list.
final class RemoveSongUITests: UITestCase {
    @MainActor
    private func launch() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Song B"].appears(within: 10))
        return app
    }

    @MainActor
    private func openLibrarySettings() -> XCUIApplication {
        let app = launch()
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["Library"].appears(within: 10))
        app.toolbars.buttons["Library"].click()
        return app
    }

    /// Whether the dialog asking about Song B shows, saying its practice
    /// history stays, that it can be put back, from the sidebar or with
    /// Edit › Undo, kept on one line, and that emptying the Trash removes
    /// it for good.
    @MainActor
    private func isAskingAboutSongB(_ app: XCUIApplication) -> Bool {
        let said = { (words: String) in
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)
            ).firstMatch
        }
        return app.staticTexts["Move “Song B” to the Trash?"].appears(within: 5)
            && said("your practice history stays").exists
            && said(
                "Put it back from the Trash at the end of the main window's sidebar, or with Edit"
            ).exists
            && said("Edit\u{00A0}›\u{00A0}Undo").exists
            && said("removes it for good").exists
            && app.buttons["Move to Trash"].exists
    }

    @MainActor
    func testMovingASongToTheTrashAsksFirstSayingItsPracticeStays() throws {
        // Arrange
        let app = openLibrarySettings()
        let remove = app.buttons["Move Song B to the Trash"]
        XCTAssertTrue(remove.appears(within: 10))

        // Act
        remove.click()

        // Assert
        XCTAssertTrue(isAskingAboutSongB(app))
    }

    /// A song moved to the Trash from Settings leaves its list and the
    /// sidebar's songs for the Trash; Edit › Undo there, as the question
    /// offers, puts it back.
    @MainActor
    func testARemovedSongLeavesTheWindowsList() throws {
        // Arrange
        let app = openLibrarySettings()
        let remove = app.buttons["Move Song B to the Trash"]
        XCTAssertTrue(remove.appears(within: 10))
        remove.click()
        let confirm = app.buttons["Move to Trash"]
        XCTAssertTrue(confirm.appears(within: 5))

        // Act
        confirm.click()

        // Assert: gone from Settings, and from the sidebar's songs into
        // its Trash, the other song kept
        XCTAssertTrue(remove.disappears(within: 10))
        let songs = app.outlines["Songs"]
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "it's in the Trash, and only there")
        XCTAssertTrue(songs.staticTexts["Song A"].exists)

        // Act: Edit › Undo in Settings, as the question says
        app.typeKey("z", modifierFlags: .command)

        // Assert: back in Settings, and among the sidebar's songs
        XCTAssertTrue(remove.appears(within: 10), "Undo puts it back from Settings")
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10))
    }

    @MainActor
    func testASongsRowMovesItToTheTrashAskingAlike() throws {
        // Arrange
        let app = launch()

        // Act
        app.outlines["Songs"].staticTexts["Song B"].rightClick()
        let item = app.outlines["Songs"].menuItems["Move to Trash…"]
        XCTAssertTrue(item.appears(within: 5))
        item.click()

        // Assert
        XCTAssertTrue(isAskingAboutSongB(app))
    }

    @MainActor
    func testCommandDeleteMovesTheOpenSongToTheTrashAndClosesIt() throws {
        // Arrange: Song B open in the player
        let app = launch()
        let songs = app.outlines["Songs"]
        songs.staticTexts["Song B"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act: asked
        app.typeKey(.delete, modifierFlags: .command)

        // Assert: asked
        XCTAssertTrue(isAskingAboutSongB(app))

        // Act: moved
        app.buttons["Move to Trash"].click()

        // Assert: closed, and gone from the list, the window titled for
        // the library
        XCTAssertTrue(app.staticTexts["Choose a Song"].appears(within: 10))
        XCTAssertTrue(app.windows["Library"].appears(within: 5), "the window titled Library")
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "it's in the Trash, and only there")
        XCTAssertTrue(songs.staticTexts["Song A"].exists)
    }

    @MainActor
    func testWithTheOpenSongGoneTheSongPracticedLastIsOffered() throws {
        // Arrange: Song A practiced yesterday, Song B open
        var library = FixtureLibrary(songs: ["Song A", "Song B"])
        library.heldAtFullSpeed = (song: "Song A", bpm: 120)
        let app = library.launch()
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10))
        songs.staticTexts["Song B"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey(.delete, modifierFlags: .command)
        XCTAssertTrue(isAskingAboutSongB(app))
        app.buttons["Move to Trash"].click()
        let continuing = app.buttons["Continue Song A"]
        XCTAssertTrue(continuing.appears(within: 10))
        XCTAssertTrue(app.buttons["Go to Today"].exists)

        // Act: Return, the default
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        XCTAssertTrue(continuing.disappears(within: 5))
    }

    @MainActor
    func testMoveToTrashIsDimmedWithNoSongChosen() throws {
        // Arrange: on Today
        let app = launch()
        XCTAssertTrue(app.staticTexts["Today"].appears(within: 10))

        // Act
        app.menuBars.menuBarItems["Song"].click()

        // Assert
        let item = app.menuBars.menuItems["Move to Trash…"]
        XCTAssertTrue(item.appears(within: 5))
        XCTAssertFalse(item.isEnabled)
    }
}
