import XCTest

/// Library → Setlists: songs to play one after another.
final class SetlistUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openSetlists(songs: [String] = ["Song A", "Song B"]) -> XCUIApplication {
        let app = FixtureLibrary(songs: songs).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Setlists"].click()
        XCTAssertTrue(app.buttons["New Setlist…"].waitForExistence(timeout: 5))
        return app
    }

    /// Makes a setlist called `name` with `songs`, in that order.
    @MainActor
    private func makeSetlist(_ app: XCUIApplication, _ name: String, songs: [String]) {
        app.buttons["New Setlist…"].click()
        let field = app.sheets.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.click()
        field.typeText(name)
        app.typeKey(.return, modifierFlags: [])
        app.buttons["Add Songs…"].click()
        for song in songs {
            let tick = app.sheets.checkBoxes[song]
            XCTAssertTrue(tick.waitForExistence(timeout: 5))
            tick.click()
        }
        app.sheets.buttons["Add"].click()
    }

    @MainActor
    private func text(_ app: XCUIApplication, containing words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)
        ).firstMatch
    }

    @MainActor
    func testASetlistKeepsItsSongsInOrder() throws {
        // Arrange
        let app = openSetlists()

        // Act
        makeSetlist(app, "Friday", songs: ["Song B", "Song A"])

        // Assert: B first, as added
        let first = text(app, containing: "1, Song B")
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "2, Song A").exists)
    }

    @MainActor
    func testARowSaysWhatToPlayItWithAndWhenToRetune() throws {
        // Arrange: a song at 120 recorded in Drop D, after one in standard
        let app = openSetlists(songs: ["Song A", "Song Dropped 120"])

        // Act
        makeSetlist(app, "Friday", songs: ["Song A", "Song Dropped 120"])

        // Assert: its tempo and tuning, and the retune it needs
        let row = text(app, containing: "2, Song Dropped 120")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "120 BPM, Drop D").waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "Retune to Drop D").exists)
        XCTAssertFalse(text(app, containing: "Retune to Standard").exists, "Song A needs none")
    }

    @MainActor
    func testAtFullSpeedASetlistKeepsEachSongsOwnSpeed() throws {
        // Arrange: a song saved at 75%
        let app = openSetlists(songs: ["Song Slowed", "Song B"])
        makeSetlist(app, "Gig", songs: ["Song Slowed"])
        XCTAssertTrue(text(app, containing: "1, Song Slowed").waitForExistence(timeout: 5))

        // Act: play it through at full speed
        app.buttons["Play at Full Speed"].click()

        // Assert: at full speed, said
        XCTAssertTrue(text(app, containing: "Gig: song 1 of 1").waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "At full speed.").exists)
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10))

        // Act: stop the setlist, leave the song and come back
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(text(app, containing: "Gig: song").waitForNonExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Song B"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Song Slowed"].click()

        // Assert: its own speed kept
        XCTAssertTrue(app.staticTexts["75%"].waitForExistence(timeout: 10), "75% kept")
    }

    @MainActor
    func testASongCanStartASetlistFromItsMenu() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let song = app.outlines["Songs"].staticTexts["Song A"]
        XCTAssertTrue(song.waitForExistence(timeout: 10))

        // Act
        song.rightClick()
        app.menuItems["Add to Setlist"].hover()
        app.menuItems["New Setlist with This Song"].click()

        // Assert
        XCTAssertTrue(text(app, containing: "1, Song A").waitForExistence(timeout: 5))
    }

    @MainActor
    func testPlayingASetlistMovesOnToTheNextSong() throws {
        // Arrange: two four-second songs
        let app = openSetlists()
        makeSetlist(app, "Friday", songs: ["Song A", "Song B"])
        XCTAssertTrue(text(app, containing: "2, Song B").waitForExistence(timeout: 5))

        // Act
        app.buttons["Play Setlist"].click()

        // Assert: Song A plays, then counts down to Song B, which plays to
        // its end. Song B's four seconds can pass before a slow runner looks
        // for its Pause button, so its end, which stays said, is what's read.
        XCTAssertTrue(text(app, containing: "Friday: song 1 of 2").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10), "Song A starts")
        XCTAssertTrue(text(app, containing: "Song B starts in").waitForExistence(timeout: 15))
        app.buttons["Play Next Now"].click()
        XCTAssertTrue(text(app, containing: "Friday: song 2 of 2").waitForExistence(timeout: 5))
        let ended = text(app, containing: "That was the last song.")
        XCTAssertTrue(ended.waitForExistence(timeout: 15))
    }

    @MainActor
    func testASetlistMovesOnPlaysAgainAndStops() throws {
        // Arrange: a setlist of two four-second songs, playing
        let app = openSetlists()
        makeSetlist(app, "Friday", songs: ["Song A", "Song B"])
        XCTAssertTrue(text(app, containing: "2, Song B").waitForExistence(timeout: 5))
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(app.buttons["Next Song"].waitForExistence(timeout: 10))

        // Act: on to Song B at once
        app.buttons["Next Song"].click()

        // Assert: Song B, then at its end, Play Again goes back to Song A
        XCTAssertTrue(text(app, containing: "Friday: song 2 of 2").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Play Again"].waitForExistence(timeout: 15))
        app.buttons["Play Again"].click()
        XCTAssertTrue(text(app, containing: "Friday: song 1 of 2").waitForExistence(timeout: 5))

        // Act: Escape stops the setlist
        app.typeKey(.escape, modifierFlags: [])

        // Assert
        XCTAssertTrue(
            text(app, containing: "Friday: song").waitForNonExistence(timeout: 5),
            "the banner is gone")
    }

    @MainActor
    func testSetlistsPassTheAccessibilityAudit() throws {
        // Arrange
        let app = openSetlists()
        makeSetlist(app, "Friday", songs: ["Song A"])
        XCTAssertTrue(text(app, containing: "1, Song A").waitForExistence(timeout: 5))

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testASongThatCanNoLongerPlaySaysSoInItsSetlist() throws {
        // Arrange: Song B in a setlist
        let app = openSetlists()
        makeSetlist(app, "Friday", songs: ["Song A", "Song B"])
        XCTAssertTrue(text(app, containing: "2, Song B").waitForExistence(timeout: 5))

        // Act: Song B's separated tracks deleted in Settings
        app.typeKey(",", modifierFlags: .command)
        app.toolbars.buttons["Library"].click()
        app.buttons["Delete Tracks of Song B"].click()
        app.buttons["Delete Tracks"].click()
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()

        // Assert: why it is dimmed, and a way to play it again
        XCTAssertTrue(text(app, containing: "2, Song B, Can't play").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Import Again…"].exists)
    }
}
