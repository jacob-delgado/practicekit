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

    /// A song whose artwork wasn't saved with its new tracks, whose file
    /// has lost its cover since: Save Artwork Again says the file has
    /// none, and its row offers Choose Artwork…, which asks for the song
    /// in the panel Song › Choose Artwork… opens; with a picture chosen
    /// since, the row says the song has artwork. The only check of the
    /// row's button reaching `SongArtwork.ask(for:)`;
    /// `ImportQueueTests.onlyASongWhoseFileHadNoArtworkOffersChoosingIt`
    /// pins which rows offer it.
    @MainActor
    func testAFileWithoutArtworkOffersChoosingSome() throws {
        // Arrange: New Song in, but for its artwork, whose file then loses
        // its cover
        let app = FixtureLibrary(
            songs: ["New Song"], imports: ["New Song+4#cover"],
            importHolds: .coverInTheWayThenGone
        ).launch()
        let queue = app.importQueue
        XCTAssertTrue(
            queue.staticTexts["Already in your library"].appears(within: 30),
            "New Song found in the library")
        queue.buttons["Separate Again…"].click()
        let replace = app.sheets.buttons["Separate Again"]
        XCTAssertTrue(replace.appears(within: 5), "asked first")
        replace.click()
        let saveAgain = queue.buttons["Save Artwork Again"]
        XCTAssertTrue(saveAgain.appears(within: 30), "the artwork said unsaved")

        // Act: Save Artwork Again
        saveAgain.click()

        // Assert: the file said to have none, and Choose Artwork… offered
        let none = queue.staticTexts.matching(
            .words(beginning: "Its artwork still wasn't saved. This file has no artwork")
        ).firstMatch
        XCTAssertTrue(none.appears(within: 10), "the file said to have no artwork")
        let choose = queue.buttons["Choose Artwork…"]
        XCTAssertTrue(choose.exists, "Choose Artwork… offered on the row")
        XCTAssertFalse(saveAgain.exists, "nothing to save again")
        try app.auditAccessibility()

        // Act: Choose Artwork…
        choose.click()

        // Assert: the panel asks for New Song
        let panel = app.sheets.firstMatch
        XCTAssertTrue(panel.appears(within: 5), "the panel asks")
        let prompt = "Choose a picture, or a song file that has artwork, for “New Song”."
        XCTAssertTrue(
            app.staticTexts.matching(.words(beginning: prompt)).firstMatch.exists,
            "the panel names the song")

        // Act: Cancel
        panel.buttons["Cancel"].click()

        // Assert: closed, the row still offering it
        XCTAssertTrue(panel.disappears(within: 5), "Cancel closes the panel")
        XCTAssertTrue(choose.exists, "Choose Artwork… still offered")

        // Act: a picture chosen for New Song from its own page, then
        // back to Import
        let sidebar = app.outlines["Songs"]
        sidebar.staticTexts["New Song"].click()
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["Choose a Picture as the Artwork"].click()
        sidebar.staticTexts["Import"].click()

        // Assert: the row says it has artwork now, not to give it some
        XCTAssertTrue(
            queue.staticTexts["The new tracks are in, and it has artwork now."].appears(
                within: 10),
            "the row says it has artwork")
        XCTAssertFalse(none.exists, "the row no longer says the file had none")
    }
}
