import XCTest

/// Save Artwork Again, on a row whose song came in without its artwork.
/// The package's ArtworkAgain tests pin why each save fails and what the
/// row says; this is the screen's one flow through it.
final class ArtworkAgainUITests: UITestCase {
    /// A song separated again whose artwork couldn't be written with its
    /// new tracks: its row says so, and why, and passes the audit; Save
    /// Artwork Again then saves the artwork alone, the song in whole,
    /// never separated once more.
    @MainActor
    func testArtworkNotSavedWithTheNewTracksIsSavedAgain() throws {
        // Arrange: New Song's file, with a cover, as long as the song in
        // the library, which has a folder where its cover goes
        let app = FixtureLibrary(
            songs: ["New Song"], imports: ["New Song+4#cover"], importHolds: .coverInTheWay
        ).launch()
        let queue = app.importQueue
        XCTAssertTrue(
            queue.staticTexts["Already in your library"].appears(within: 30),
            "New Song found in the library")
        queue.buttons["Separate Again…"].click()
        let replace = app.sheets.buttons["Separate Again"]
        XCTAssertTrue(replace.appears(within: 5), "asked first")

        // Act: separated again
        replace.click()

        // Assert: in, but for its artwork, said with why
        let unsaved = queue.staticTexts.matching(
            .words(
                beginning: "The new tracks are in, but its artwork wasn't saved. It couldn't be "
                    + "written in your library.")
        ).firstMatch
        XCTAssertTrue(unsaved.appears(within: 30), "the artwork said unsaved, and why")
        let saveAgain = queue.buttons["Save Artwork Again"]
        XCTAssertTrue(saveAgain.exists, "Save Artwork Again offered")
        XCTAssertFalse(queue.buttons["Separate Again…"].exists, "not offered to separate again")
        try app.auditAccessibility()

        // Act: the way since clear
        saveAgain.click()

        // Assert: in whole
        XCTAssertTrue(queue.staticTexts["Imported"].appears(within: 10), "its artwork saved")
        XCTAssertTrue(saveAgain.disappears(within: 5), "nothing left to save")
    }
}
