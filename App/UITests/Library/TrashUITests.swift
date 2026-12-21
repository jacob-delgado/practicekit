import XCTest

/// A song moved to the Trash and put back: the sidebar's Trash section,
/// Edit › Undo Move to Trash, and Put Back by File › Put Back's ⌘⌫ on a
/// Trash row. Which songs the Trash lists, and that one emptied from it
/// is listed nowhere, are pinned in the package (`SongTrashTests`), and
/// Put Back's refusals (`SongStorageTests`); these check the app's glue:
/// `SongRemoval.confirm` and `putBack`, the undo it registers, and the
/// menu's swap of Move to Trash… for Put Back.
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

    /// Moves Song B to the Trash from its row's menu, confirming.
    @MainActor
    private func moveSongBToTheTrash(
        _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        app.outlines["Songs"].staticTexts["Song B"].rightClick()
        app.menuItems["Move to Trash…"].click()
        let confirm = app.buttons["Move to Trash"]
        XCTAssertTrue(confirm.appears(within: 5), "the move is asked", file: file, line: line)
        confirm.click()
    }
}
