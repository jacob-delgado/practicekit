import XCTest

/// Library → Setlists: songs to play one after another.
final class SetlistUITests: UITestCase {
    @MainActor
    private func openSetlists(songs: [String] = ["Song A", "Song B"]) -> XCUIApplication {
        let app = FixtureLibrary(songs: songs).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Setlists"].click()
        XCTAssertTrue(app.buttons["New Setlist…"].appears(within: 5))
        return app
    }

    /// Makes a setlist called `name` with `songs`, in that order.
    @MainActor
    private func makeSetlist(_ app: XCUIApplication, _ name: String, songs: [String]) {
        app.buttons["New Setlist…"].click()
        let field = app.sheets.textFields.firstMatch
        XCTAssertTrue(field.appears(within: 5))
        field.click()
        field.typeText(name)
        app.typeKey(.return, modifierFlags: [])
        app.buttons["Add Songs…"].click()
        for song in songs {
            let tick = app.sheets.checkBoxes[song]
            XCTAssertTrue(tick.appears(within: 5))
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
        XCTAssertTrue(first.appears(within: 5))
        XCTAssertTrue(text(app, containing: "2, Song A").exists)
    }

    @MainActor
    func testAtFullSpeedASetlistKeepsEachSongsOwnSpeed() throws {
        // Arrange: a song saved at 75%
        let app = openSetlists(songs: ["Song Slowed", "Song B"])
        makeSetlist(app, "Gig", songs: ["Song Slowed"])
        XCTAssertTrue(text(app, containing: "1, Song Slowed").appears(within: 5))

        // Act: play it through at full speed
        app.buttons["Play at Full Speed"].click()

        // Assert: at full speed, said
        XCTAssertTrue(text(app, containing: "Song 1 of 1").appears(within: 10))
        XCTAssertTrue(text(app, containing: "At full speed.").exists)
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10))

        // Act: stop the setlist
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Setlist"].disappears(within: 5))

        // Assert: back at its practice speed
        XCTAssertTrue(app.staticTexts["75%"].appears(within: 5), "75% again")

        // Act: leave the song and come back
        app.typeKey(.upArrow, modifierFlags: .option)  // a change, so the song's setup is saved
        app.outlines["Songs"].staticTexts["Song B"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Song Slowed"].click()

        // Assert: its own speed kept
        XCTAssertTrue(app.staticTexts["75%"].appears(within: 10), "75% kept")
    }

    /// Along the way, the only check of Song › Add to Setlist, the row's
    /// menu's in the menu bar, as the HIG asks: it adds the song the
    /// window shows, as the row's does.
    @MainActor
    func testASongCanStartASetlistFromItsMenuAndJoinOneFromTheSongMenu() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        let sidebar = app.outlines["Songs"]
        let song = sidebar.staticTexts["Song A"]
        XCTAssertTrue(song.appears(within: 10))

        // Act: the row's menu, not the Song menu's of the same name
        song.rightClick()
        sidebar.menuItems["Add to Setlist"].hover()
        sidebar.menuItems["New Setlist with This Song"].click()

        // Assert
        XCTAssertTrue(text(app, containing: "1, Song A").appears(within: 5))

        // Act: Song B chosen, then Song › Add to Setlist › New Setlist
        sidebar.staticTexts["Song B"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song B opens")
        app.menuBars.menuBarItems["Song"].click()
        app.menuBars.menuItems["Add to Setlist"].click()
        let setlist = app.menuBars.menuItems["New Setlist"]
        XCTAssertTrue(setlist.appears(within: 5), "Add to Setlist opens")
        setlist.click()
        sidebar.staticTexts["Setlists"].click()

        // Assert: second in the setlist
        XCTAssertTrue(
            text(app, containing: "2, Song B").appears(within: 5), "Song › Add to Setlist adds it")
    }

    @MainActor
    func testPlayingASetlistMovesOnToTheNextSong() throws {
        // Arrange: two four-second songs
        let app = openSetlists()
        makeSetlist(app, "Friday", songs: ["Song A", "Song B"])
        XCTAssertTrue(text(app, containing: "2, Song B").appears(within: 5))

        // Act
        app.buttons["Play Setlist"].click()

        // Assert: Song A plays, then after its countdown Song B plays to its
        // end. The countdown and Song B last four seconds each, which a slow
        // runner can pass between two looks (CI's did, and missed the
        // countdown), so the end, which stays said, is what's read. Play
        // Next Now is SetlistPlaythroughTests' to prove.
        XCTAssertTrue(text(app, containing: "Song 1 of 2").appears(within: 10))
        XCTAssertTrue(app.buttons["Pause"].appears(within: 10), "Song A starts")
        XCTAssertTrue(text(app, containing: "All 2 songs played").appears(within: 30))
        XCTAssertTrue(text(app, containing: "That was the last song.").exists)
    }

    @MainActor
    func testASetlistMovesOnPlaysAgainAndStops() throws {
        // Arrange: a setlist of a 64-second song, which a slow runner can't
        // see end before Next Song, then a four-second one, playing
        let app = openSetlists(songs: ["Song Long", "Song B"])
        makeSetlist(app, "Friday", songs: ["Song Long", "Song B"])
        XCTAssertTrue(text(app, containing: "2, Song B").appears(within: 5))
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(app.buttons["Pause"].appears(within: 10))
        XCTAssertTrue(app.buttons["Next Song"].appears(within: 5))

        // Act: on to Song B at once
        app.buttons["Next Song"].click()

        // Assert: Song B played to its end. Its four seconds can pass
        // between two looks on a slow runner (CI's did, and missed "Song 2
        // of 2"), so the end, which stays said, is what's read: only Next
        // Song reaches it before the first song's 64 seconds are up
        XCTAssertTrue(
            app.buttons["Play Again"].appears(within: 20), "Next Song moved on to Song B's end")
        XCTAssertTrue(
            text(app, containing: "All 2 songs played").exists, "the setlist says it ended")

        // Act: Play Again
        app.buttons["Play Again"].click()

        // Assert: back to the first
        XCTAssertTrue(
            text(app, containing: "Song 1 of 2").appears(within: 5),
            "Play Again goes back to the first")

        // Act: Escape stops the setlist
        app.typeKey(.escape, modifierFlags: [])

        // Assert
        XCTAssertTrue(
            app.buttons["Stop Setlist"].disappears(within: 5),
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
        XCTAssertTrue(again.appears(within: 5))
        again.click()
        app.sheets.buttons["Add"].click()
        XCTAssertTrue(text(app, containing: "2, Song Long").appears(within: 5))
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(text(app, containing: "Song 1 of 2").appears(within: 10))
        let clock = { (seconds: ClosedRange<Int>) in
            let times = seconds.map { String(format: "0:%02d", $0) }
            return app.staticTexts.matching(
                NSPredicate(format: "label IN %@ OR value IN %@", times, times)
            ).firstMatch
        }
        XCTAssertTrue(clock(8...30).appears(within: 30))

        // Act: on to the same song, paused at once to read where it plays
        app.buttons["Next Song"].click()
        app.typeKey(" ", modifierFlags: [])

        // Assert: its second time, from the top
        XCTAssertTrue(text(app, containing: "Song 2 of 2").appears(within: 5))
        XCTAssertTrue(app.buttons["Play"].appears(within: 5), "paused")
        XCTAssertTrue(clock(0...5).exists)
    }

    @MainActor
    func testAFirstSongThatNeedsARetuneWaitsForPlay() throws {
        // Arrange: a setlist opening with a song recorded in Drop D
        let app = openSetlists(songs: ["Song Dropped 120", "Song A"])
        makeSetlist(app, "Friday", songs: ["Song Dropped 120", "Song A"])
        XCTAssertTrue(text(app, containing: "2, Song A").appears(within: 5))
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(
            text(app, containing: "Retune to Drop D, then press Play").appears(within: 10)
        )
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "waiting, not playing")

        // Act
        app.typeKey(.space, modifierFlags: [])

        // Assert: it plays to its end, then waits to retune back for
        // Song A, in standard tuning
        XCTAssertTrue(
            text(app, containing: "Next: Song A. Retune to").appears(within: 15))
        XCTAssertTrue(text(app, containing: "then press Play Next").exists)
        XCTAssertTrue(app.buttons["Play Next"].exists)
    }

    /// A row says what to play its song with and when to retune for it,
    /// and Next Song into a retune pauses the song playing until Play.
    @MainActor
    func testARowSaysItsRetuneAndNextSongIntoItPausesAndWaits() throws {
        // Arrange
        let app = openSetlists(songs: ["Song Long", "Song Dropped 120"])

        // Act: a 64-second song in standard tuning, then one at 120
        // recorded in Drop D
        makeSetlist(app, "Friday", songs: ["Song Long", "Song Dropped 120"])

        // Assert: the second's row says its tempo and tuning, and the
        // retune it needs
        let row = text(app, containing: "2, Song Dropped 120")
        XCTAssertTrue(row.appears(within: 5))
        XCTAssertTrue(text(app, containing: "Retune to Drop D").appears(within: 5))
        XCTAssertTrue(text(app, containing: "about 120 BPM").exists)
        XCTAssertFalse(
            text(app, containing: "Retune to Standard").exists, "Song Long needs none")

        // Act: played, then on to the next song mid-song
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(app.buttons["Pause"].appears(within: 10))
        app.buttons["Next Song"].click()

        // Assert: the song pauses while the guitar is retuned
        XCTAssertTrue(
            text(app, containing: "Retune to Drop D, then press Play").appears(within: 5))
        XCTAssertTrue(app.buttons["Play"].appears(within: 5), "paused for the retune")

        // Act: Escape stops the setlist
        app.typeKey(.escape, modifierFlags: [])

        // Assert: still on the first song, which doesn't start
        XCTAssertTrue(app.buttons["Stop Setlist"].disappears(within: 5))
        XCTAssertTrue(app.windows["Song Long"].exists, "still on Song Long")
        XCTAssertTrue(app.buttons["Play"].exists, "still paused")
    }

    /// Along the way, the window is titled for the screen it shows.
    @MainActor
    func testSetlistsPassTheAccessibilityAudit() throws {
        // Arrange
        let app = openSetlists()
        makeSetlist(app, "Friday", songs: ["Song A"])
        XCTAssertTrue(text(app, containing: "1, Song A").appears(within: 5))

        // Act & Assert
        XCTAssertTrue(app.windows["Setlists"].appears(within: 5), "the window titled Setlists")
        try app.auditAccessibility()
    }

    @MainActor
    func testASongThatCanNoLongerPlaySaysSoInItsSetlist() throws {
        // Arrange: Song B in a setlist
        let app = openSetlists()
        makeSetlist(app, "Friday", songs: ["Song A", "Song B"])
        XCTAssertTrue(text(app, containing: "2, Song B").appears(within: 5))

        // Act: Song B's separated tracks deleted in Settings
        app.deleteTracksInSettings(of: "Song B")

        // Assert: why it is dimmed, and a way to play it again
        XCTAssertTrue(text(app, containing: "2, Song B, Can't play").appears(within: 10))
        XCTAssertTrue(app.buttons["Import Again…"].exists)
    }

    /// A song of a setlist moved to the Trash says so in its row, with
    /// Put Back, which brings it back into the setlist's songs to play.
    @MainActor
    func testASongInTheTrashOffersPutBackInItsSetlist() throws {
        // Arrange: Song B in a setlist, then moved to the Trash
        let app = openSetlists()
        makeSetlist(app, "Friday", songs: ["Song A", "Song B"])
        XCTAssertTrue(text(app, containing: "2, Song B").appears(within: 5))
        app.outlines["Songs"].staticTexts["Song B"].rightClick()
        // The row's menu, not the Song menu's item of the same name.
        let item = app.outlines["Songs"].menuItems["Move to Trash…"]
        XCTAssertTrue(item.appears(within: 5), "Song B's menu opens")
        item.click()
        XCTAssertTrue(app.buttons["Move to Trash"].appears(within: 5), "the move is asked")
        app.buttons["Move to Trash"].click()
        let inTrash = text(app, containing: "2, Song B, In the Trash")

        // Act: back on Setlists
        app.outlines["Songs"].staticTexts["Setlists"].click()

        // Assert: the row says where the song is
        XCTAssertTrue(inTrash.appears(within: 10), "the row says it's in the Trash")

        // Act: Put Back, from its row
        app.buttons["Put Back"].click()

        // Assert: back among the setlist's songs to play
        XCTAssertTrue(inTrash.disappears(within: 10), "the row no longer says so")
        XCTAssertTrue(text(app, containing: "2, Song B").exists)
    }

    @MainActor
    func testFileNewSetlistMakesOneFromAnyScreen() throws {
        // Arrange: on Today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.staticTexts["Today"].appears(within: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["New Setlist…"].click()

        // Assert: on Setlists, asked for its name
        XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 5))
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
        XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "New Setlist…").count, 1)
    }
}
