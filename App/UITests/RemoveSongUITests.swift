import XCTest

/// Moving a song to the Trash, from Settings › Library, the song's row in
/// the sidebar or File › Move to Trash (⌘⌫): asked first alike, saying
/// what goes and what stays, then gone from the window's list.
final class RemoveSongUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Song B"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func openLibrarySettings() -> XCUIApplication {
        let app = launch()
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["Library"].waitForExistence(timeout: 10))
        app.toolbars.buttons["Library"].click()
        return app
    }

    /// Whether the dialog asking about Song B shows, saying its practice
    /// stays and how to bring it back.
    @MainActor
    private func isAskingAboutSongB(_ app: XCUIApplication) -> Bool {
        let said = { (words: String) in
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)
            ).firstMatch
        }
        return app.staticTexts["Move “Song B” to the Trash?"].waitForExistence(timeout: 5)
            && said("Your practice with it stays in your journal").exists
            && said("drag its folder from the Trash back into").exists
            && app.buttons["Move to Trash"].exists
    }

    @MainActor
    func testMovingASongToTheTrashAsksFirstSayingItsPracticeStays() throws {
        // Arrange
        let app = openLibrarySettings()
        let remove = app.buttons["Move Song B to the Trash"]
        XCTAssertTrue(remove.waitForExistence(timeout: 10))

        // Act
        remove.click()

        // Assert
        XCTAssertTrue(isAskingAboutSongB(app))
    }

    @MainActor
    func testARemovedSongLeavesTheWindowsList() throws {
        // Arrange
        let app = openLibrarySettings()
        let remove = app.buttons["Move Song B to the Trash"]
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        remove.click()
        let confirm = app.buttons["Move to Trash"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))

        // Act
        confirm.click()

        // Assert: gone from Settings and the sidebar, the other song kept
        XCTAssertTrue(remove.waitForNonExistence(timeout: 10))
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(songs.staticTexts["Song A"].exists)
    }

    @MainActor
    func testASongsRowMovesItToTheTrashAskingAlike() throws {
        // Arrange
        let app = launch()

        // Act
        app.outlines["Songs"].staticTexts["Song B"].rightClick()
        let item = app.outlines["Songs"].menuItems["Move to Trash…"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))

        // Act: asked
        app.typeKey(.delete, modifierFlags: .command)

        // Assert: asked
        XCTAssertTrue(isAskingAboutSongB(app))

        // Act: moved
        app.buttons["Move to Trash"].click()

        // Assert: closed, and gone from the list
        XCTAssertTrue(app.staticTexts["Choose a Song"].waitForExistence(timeout: 10))
        XCTAssertTrue(songs.staticTexts["Song B"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(songs.staticTexts["Song A"].exists)
    }

    @MainActor
    func testWithTheOpenSongGoneTheSongPracticedLastIsOffered() throws {
        // Arrange: Song A practiced yesterday, Song B open
        var library = FixtureLibrary(songs: ["Song A", "Song B"])
        library.heldAtFullSpeed = (song: "Song A", bpm: 120)
        let app = library.launch()
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].waitForExistence(timeout: 10))
        songs.staticTexts["Song B"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.typeKey(.delete, modifierFlags: .command)
        XCTAssertTrue(isAskingAboutSongB(app))
        app.buttons["Move to Trash"].click()
        let continuing = app.buttons["Continue Song A"]
        XCTAssertTrue(continuing.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Go to Today"].exists)

        // Act: Return, the default
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        XCTAssertTrue(continuing.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testMoveToTrashIsDimmedWithNoSongChosen() throws {
        // Arrange: on Today
        let app = launch()
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()

        // Assert
        let item = app.menuBars.menuItems["Move to Trash…"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        XCTAssertFalse(item.isEnabled)
    }
}
