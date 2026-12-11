import XCTest

/// Removing a song from the library, from Settings › Library: asked first,
/// saying what goes and what stays, then gone from the window's list.
final class RemoveSongUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openLibrarySettings() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Song B"].waitForExistence(timeout: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["Library"].waitForExistence(timeout: 10))
        app.toolbars.buttons["Library"].click()
        return app
    }

    @MainActor
    func testRemovingASongAsksFirstSayingItsPracticeStays() throws {
        // Arrange
        let app = openLibrarySettings()
        let remove = app.buttons["Remove Song B from Library"]
        XCTAssertTrue(remove.waitForExistence(timeout: 10))

        // Act
        remove.click()

        // Assert
        XCTAssertTrue(
            app.staticTexts["Remove Song B from your library?"].waitForExistence(timeout: 5))
        let stays = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@",
                "Your practice with it stays in your journal",
                "Your practice with it stays in your journal")
        ).firstMatch
        XCTAssertTrue(stays.exists)
        XCTAssertTrue(app.buttons["Move to Trash"].exists)
    }

    @MainActor
    func testARemovedSongLeavesTheWindowsList() throws {
        // Arrange
        let app = openLibrarySettings()
        let remove = app.buttons["Remove Song B from Library"]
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
}
