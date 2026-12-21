import XCTest

/// A song moved to the Trash and put back: the sidebar's Trash section,
/// Edit › Undo Move to Trash, and Put Back by File › Put Back's ⌘⌫ on a
/// Trash row. Which songs the Trash lists, and that one emptied from it
/// is listed nowhere, are pinned in the package (`SongTrashTests`), and
/// Put Back's refusals (`SongStorageTests`); these check the app's glue:
/// `SongRemoval.confirm` and `putBack`, the undo it registers, a note
/// the journal refuses, and the menu's swap of Move to Trash… for Put
/// Back.
final class TrashUITests: UITestCase {
    /// Moved to the Trash, a song is listed in the Trash section, which
    /// passes the audit; ⌘Z puts it back; moved again, ⌘⌫ on its Trash row
    /// puts it back and opens it.
    @MainActor
    func testASongMovedToTheTrashIsPutBackByUndoAndByItsRow() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10), "Song B is listed")
        let putBack = songs.buttons["Put Back “Song B”"]

        // Act: Move to Trash…, from its row
        moveSongBToTheTrash(app)

        // Assert: in the Trash
        XCTAssertTrue(putBack.appears(within: 10), "the Trash section lists it")
        try app.auditAccessibility()

        // Act: Edit › Undo Move to Trash
        app.typeKey("z", modifierFlags: .command)

        // Assert: back in the library
        XCTAssertTrue(putBack.disappears(within: 10), "the Trash section goes")
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10), "Song B is listed again")

        // Act: moved again, then ⌘⌫ on its Trash row
        moveSongBToTheTrash(app)
        XCTAssertTrue(putBack.appears(within: 10), "the Trash section lists it again")
        songs.staticTexts["Song B"].click()
        app.typeKey(.delete, modifierFlags: .command)

        // Assert: put back, and open
        XCTAssertTrue(putBack.disappears(within: 10), "File › Put Back puts it back")
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "the song opens")
    }

    /// A move to the Trash the journal refuses, leaving it open, is said
    /// in the window at once, the folder back in the library, and Try
    /// Again asks again; the journal notes the second.
    @MainActor
    func testAMoveToTheTrashTheJournalRefusesIsSaidAndTriedAgain() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A", "Song B"])
        library.journal = .trashNoteRefused
        let app = library.launch()
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10), "Song B is listed")

        // Act: Move to Trash…, refused
        moveSongBToTheTrash(app)

        // Assert: said, and still listed
        let tryAgain = app.buttons["Try Again"]
        XCTAssertTrue(tryAgain.appears(within: 10), "the window says the move failed")
        XCTAssertTrue(
            app.staticTexts["Couldn't Move to the Trash"].exists, "the alert names what failed")
        XCTAssertTrue(app.buttons["OK"].exists, "OK puts it aside")
        try app.auditAccessibility()
        XCTAssertTrue(songs.staticTexts["Song B"].exists, "Song B is still in the library")

        // Act: Try Again, confirming
        tryAgain.click()
        let confirm = app.buttons["Move to Trash"]
        XCTAssertTrue(confirm.appears(within: 5), "the move is asked again")
        confirm.click()

        // Assert: in the Trash
        XCTAssertTrue(
            songs.buttons["Put Back “Song B”"].appears(within: 10), "the Trash section lists it")
    }

    /// Moves Song B to the Trash from its row's menu, confirming.
    @MainActor
    private func moveSongBToTheTrash(
        _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let songs = app.outlines["Songs"]
        songs.staticTexts["Song B"].rightClick()
        // The row's menu, not File's item of the same name.
        let item = songs.menuItems["Move to Trash…"]
        XCTAssertTrue(item.appears(within: 5), "the row's menu opens", file: file, line: line)
        item.click()
        let confirm = app.buttons["Move to Trash"]
        XCTAssertTrue(confirm.appears(within: 5), "the move is asked", file: file, line: line)
        confirm.click()
    }
}
