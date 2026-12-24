import XCTest

/// A just-imported song's instruments on the Import screen: each heard
/// on its own, and what a track that can't be read offers.
final class StemPreviewUITests: UITestCase {
    /// A track of a song just imported that can't be read is said so in
    /// its row, its Listen dimmed, and the song offers a way on: Show in
    /// Finder, and Separate Again… from the row's own file, asked first.
    @MainActor
    func testATrackThatCantBeReadOffersAWayOn() throws {
        // Arrange: New Song's vocals damaged as it is imported
        let app = FixtureLibrary(
            songs: [], imports: ["New Song"], importHolds: .stemUnreadable
        ).launch()
        let queue = app.importQueue

        // Act: imported, and its instruments read
        let imported = queue.staticTexts["Imported"].appears(within: 30)

        // Assert: the vocals said unreadable and dimmed, the rest playable
        XCTAssertTrue(imported, "New Song imported")
        XCTAssertTrue(
            queue.staticTexts["Couldn't be read"].appears(within: 10), "the vocals unreadable")
        XCTAssertFalse(
            queue.buttons["Listen to Vocals of New Song"].isEnabled, "the vocals' Listen dimmed")
        XCTAssertTrue(
            queue.buttons["Listen to Drums of New Song"].isEnabled, "the drums' Listen on")

        // Assert: a way on, and the screen passes the audit
        XCTAssertTrue(
            queue.buttons["Show the Unreadable Tracks of New Song in Finder"].exists,
            "Show in Finder")
        let separateAgain = queue.buttons["Separate New Song Again…"]
        XCTAssertTrue(separateAgain.exists, "Separate Again…")
        try app.auditAccessibility()

        // Act: Separate Again…, then confirmed
        separateAgain.click()
        let confirm = app.sheets.buttons["Separate Again"].firstMatch
        XCTAssertTrue(confirm.appears(within: 5), "asked first")
        confirm.click()

        // Assert: made again from the row's file, not asked for one; in
        // line at once, as its vocals are damaged again as it's made
        XCTAssertTrue(
            queue.staticTexts["Couldn't be read"].disappears(within: 10),
            "the song in line again")
        XCTAssertTrue(app.dialogs.firstMatch.staysAway(for: 2), "no Open panel")
    }

    /// An instrument heard on its own stops as its song scrolls out of
    /// view, where its Stop can't be pressed.
    @MainActor
    func testAnInstrumentStopsAsItsSongScrollsAway() throws {
        // Arrange: three songs imported in the smallest window, the
        // first's drums playing
        let app = FixtureLibrary(
            songs: [], imports: ["Song One", "Song Two", "Song Three"], screen: "800x600"
        ).launch()
        let queue = app.importQueue
        XCTAssertTrue(queue.buttons["Listen to Drums of Song Three"].appears(within: 60))
        queue.buttons["Listen to Drums of Song One"].click()
        let stop = queue.buttons["Stop Drums"]
        XCTAssertTrue(stop.appears(within: 5))

        // Act: down to the last song, past the first's instruments
        queue.scroll(byDeltaX: 0, deltaY: -20_000)
        XCTAssertTrue(
            queue.buttons["Listen to Bass of Song One"].satisfies(within: 5) { !$0.isHittable },
            "the first song's instruments out of view")

        // Assert
        XCTAssertTrue(stop.disappears(within: 5))
    }
}
