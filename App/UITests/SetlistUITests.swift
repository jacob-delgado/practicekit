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
        XCTAssertTrue(text(app, containing: "Retune to Drop D").waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, containing: "about 120 BPM").exists)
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
        XCTAssertTrue(text(app, containing: "Song 1 of 1").waitForExistence(timeout: 10))
        XCTAssertTrue(text(app, containing: "At full speed.").exists)
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10))

        // Act: stop the setlist
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Setlist"].waitForNonExistence(timeout: 5))

        // Assert: back at its practice speed
        XCTAssertTrue(app.staticTexts["75%"].waitForExistence(timeout: 5), "75% again")

        // Act: leave the song and come back
        app.typeKey(.upArrow, modifierFlags: .option)  // a change, so the song's setup is saved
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

        // Assert: Song A plays, then after its countdown Song B plays to its
        // end. The countdown and Song B last four seconds each, which a slow
        // runner can pass between two looks (CI's did, and missed the
        // countdown), so the end, which stays said, is what's read. Play
        // Next Now is SetlistPlaythroughTests' to prove.
        XCTAssertTrue(text(app, containing: "Song 1 of 2").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10), "Song A starts")
        XCTAssertTrue(text(app, containing: "All 2 songs played").waitForExistence(timeout: 30))
        XCTAssertTrue(text(app, containing: "That was the last song.").exists)
    }

    @MainActor
    func testASetlistMovesOnPlaysAgainAndStops() throws {
        // Arrange: a setlist of a 64-second song, which a slow runner can't
        // see end before Next Song, then a four-second one, playing
        let app = openSetlists(songs: ["Song Long", "Song B"])
        makeSetlist(app, "Friday", songs: ["Song Long", "Song B"])
        XCTAssertTrue(text(app, containing: "2, Song B").waitForExistence(timeout: 5))
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Next Song"].waitForExistence(timeout: 5))

        // Act: on to Song B at once
        app.buttons["Next Song"].click()

        // Assert: Song B, then at its end, Play Again goes back to the first
        XCTAssertTrue(text(app, containing: "Song 2 of 2").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Play Again"].waitForExistence(timeout: 15))
        app.buttons["Play Again"].click()
        XCTAssertTrue(text(app, containing: "Song 1 of 2").waitForExistence(timeout: 5))

        // Act: Escape stops the setlist
        app.typeKey(.escape, modifierFlags: [])

        // Assert
        XCTAssertTrue(
            app.buttons["Stop Setlist"].waitForNonExistence(timeout: 5),
            "the banner is gone")
    }

    @MainActor
    func testNextSongWithTheSameSongNextPlaysItFromTheTop() throws {
        // Arrange: a setlist of a 64-second song twice, played eight or
        // more seconds into its first time
        let app = openSetlists(songs: ["Song Long"])
        makeSetlist(app, "Twice", songs: ["Song Long"])
        app.buttons["Add Songs…"].click()
        let again = app.sheets.checkBoxes["Song Long"]
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        again.click()
        app.sheets.buttons["Add"].click()
        XCTAssertTrue(text(app, containing: "2, Song Long").waitForExistence(timeout: 5))
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(text(app, containing: "Song 1 of 2").waitForExistence(timeout: 10))
        let clock = { (seconds: ClosedRange<Int>) in
            let times = seconds.map { String(format: "0:%02d", $0) }
            return app.staticTexts.matching(
                NSPredicate(format: "label IN %@ OR value IN %@", times, times)
            ).firstMatch
        }
        XCTAssertTrue(clock(8...30).waitForExistence(timeout: 30))

        // Act: on to the same song, paused at once to read where it plays
        app.buttons["Next Song"].click()
        app.typeKey(" ", modifierFlags: [])

        // Assert: its second time, from the top
        XCTAssertTrue(text(app, containing: "Song 2 of 2").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5), "paused")
        XCTAssertTrue(clock(0...5).exists)
    }

    @MainActor
    func testAFirstSongThatNeedsARetuneWaitsForPlay() throws {
        // Arrange: a setlist opening with a song recorded in Drop D
        let app = openSetlists(songs: ["Song Dropped 120", "Song A"])
        makeSetlist(app, "Friday", songs: ["Song Dropped 120", "Song A"])
        XCTAssertTrue(text(app, containing: "2, Song A").waitForExistence(timeout: 5))
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(
            text(app, containing: "Retune to Drop D, then press Play").waitForExistence(timeout: 10)
        )
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10), "waiting, not playing")

        // Act
        app.typeKey(.space, modifierFlags: [])

        // Assert: it plays to its end, then waits to retune back for
        // Song A, in standard tuning
        XCTAssertTrue(
            text(app, containing: "Next: Song A. Retune to").waitForExistence(timeout: 15))
        XCTAssertTrue(text(app, containing: "then press Play Next").exists)
        XCTAssertTrue(app.buttons["Play Next"].exists)
    }

    @MainActor
    func testNextSongThatNeedsARetunePausesTheSongAndWaits() throws {
        // Arrange: a 64-second song, then one recorded in Drop D, playing
        let app = openSetlists(songs: ["Song Long", "Song Dropped 120"])
        makeSetlist(app, "Friday", songs: ["Song Long", "Song Dropped 120"])
        XCTAssertTrue(text(app, containing: "2, Song Dropped 120").waitForExistence(timeout: 5))
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))

        // Act: on to the next song mid-song
        app.buttons["Next Song"].click()

        // Assert: the song pauses while the guitar is retuned
        XCTAssertTrue(
            text(app, containing: "Retune to Drop D, then press Play").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5), "paused for the retune")

        // Act: Escape stops the setlist
        app.typeKey(.escape, modifierFlags: [])

        // Assert: still on the first song, which doesn't start
        XCTAssertTrue(app.buttons["Stop Setlist"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.windows["Song Long"].exists, "still on Song Long")
        XCTAssertTrue(app.buttons["Play"].exists, "still paused")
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

    @MainActor
    func testFileNewSetlistMakesOneFromAnyScreen() throws {
        // Arrange: on Today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["New Setlist…"].click()

        // Assert: on Setlists, asked for its name
        XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No Setlists Yet"].exists)
    }

    @MainActor
    func testWithNoSetlistsTheEmptyStateMakesOne() throws {
        // Arrange
        let app = openSetlists()
        XCTAssertTrue(app.staticTexts["No Setlists Yet"].exists)

        // Act: File › New Setlist…'s key
        app.typeKey("n", modifierFlags: [.command, .option])

        // Assert: one button for it on the screen, and a setlist to name
        XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "New Setlist…").count, 1)
    }
}
