import XCTest

final class ImportUITests: UITestCase {
    /// A song imported, from launch to the player. Along the way: it is in
    /// the sidebar; what analysis found shows, its pitch with its unit;
    /// it isn't offered to import again, as it would be made the same;
    /// its drums play on their own; the screen at its fullest passes the
    /// accessibility audit; Remove from List leaves it in the library;
    /// and it opens in the player.
    @MainActor
    func testAnImportedSongIsHeardTakenOffTheListAndPlayed() throws {
        // Act: launched with New Song to import
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let queue = app.importQueue

        // Assert: imported, and in the library
        XCTAssertTrue(queue.staticTexts["Imported"].appears(within: 30), "New Song imported")
        let song = app.outlines["Songs"].staticTexts["New Song"]
        XCTAssertTrue(song.appears(within: 10), "New Song in the sidebar")

        // Assert: found, not "so far", once imported; its pitch as the
        // player says it, never "standard pitch", which reads as standard
        // tuning; "A = 440 Hz" held together by spaces that don't break
        let found = queue.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH 'Found: ' AND value ENDSWITH %@",
                "in tune with A\u{00A0}=\u{00A0}440\u{00A0}Hz"))
        XCTAssertTrue(found.firstMatch.appears(within: 5), "what analysis found, A = 440 Hz")
        XCTAssertFalse(
            queue.buttons["Import Again"].exists || queue.buttons["Separate Again"].exists,
            "no Import Again for a song just imported")

        // Act: its drums on their own
        queue.buttons["Listen to Drums of New Song"].click()

        // Assert: playing, and the screen passes the audit
        XCTAssertTrue(app.buttons["Stop Drums"].appears(within: 5), "the drums playing")
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "stem-preview"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()

        // Act: off the list
        queue.buttons["Remove from List"].click()

        // Assert: the list empty, the song still in the library
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].appears(within: 5), "the list empty")
        XCTAssertTrue(
            song.satisfies(within: 5) { $0.isHittable }, "New Song still in the sidebar")

        // Act: open it
        song.click()

        // Assert
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "New Song open in the player")
    }

    /// Separate Again on a song the library has: asked first, and
    /// cancelled, it leaves the song as it was; asked again and confirmed,
    /// the song is separated again; and Clear Finished then empties the
    /// list.
    @MainActor
    func testASongInTheLibraryIsSeparatedAgainOnlyOnceConfirmed() throws {
        // Arrange: the file is as long as the song in the library, so it is it
        let app = FixtureLibrary(songs: ["New Song"], imports: ["New Song+4"]).launch()
        let queue = app.importQueue
        XCTAssertTrue(
            queue.staticTexts["Already in your library"].appears(within: 30),
            "New Song found in the library")

        // Act: asked, then cancelled
        queue.buttons["Separate Again"].click()
        let asked = app.sheets.staticTexts["Separate “New Song” again?"].appears(within: 5)
        app.sheets.buttons["Cancel"].click()

        // Assert: the song left as it was
        XCTAssertTrue(asked, "asked before separating it again")
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5), "the question gone")
        XCTAssertTrue(queue.staticTexts["Already in your library"].exists, "left as it was")

        // Act: asked again, and confirmed
        queue.buttons["Separate Again"].click()
        let replace = app.sheets.buttons["Separate Again"]
        XCTAssertTrue(replace.appears(within: 5), "asked again")
        replace.click()

        // Assert: separated again
        XCTAssertTrue(queue.staticTexts["Imported"].appears(within: 30), "separated again")

        // Act: clear the finished songs
        app.buttons["Clear Finished"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].appears(within: 5), "the list empty")
    }

    /// A song waiting its turn left out, then the song importing stopped.
    /// Along the way: the queue's name says how many songs it holds, as
    /// VoiceOver said of the list it was; Don't Import leaves the song
    /// importing alone; Stop stops it, which is then offered to import
    /// again and kept by Clear Finished, which isn't offered. The
    /// window's only call of the runner's Stop and Don't Import;
    /// ImportRunnerTests and ImportQueueCommandTests pin their rules.
    @MainActor
    func testASongWaitingIsLeftOutAndTheSongImportingStopped() throws {
        // Arrange: Song One holds separating, so Song Two waits
        let app = FixtureLibrary(
            songs: [], imports: ["Song One", "Song Two"], importHolds: .separation
        ).launch()
        let queue = app.importQueue
        let leaveOut = queue.buttons["Don't Import"]
        XCTAssertTrue(leaveOut.appears(within: 10), "Song Two waiting")
        let named = queue.label

        // Act: leave Song Two out
        leaveOut.click()

        // Assert: off the list, the song importing carrying on
        XCTAssertEqual(named, "Import Queue, 2 songs", "the queue named with two songs")
        XCTAssertTrue(
            queue.satisfies(within: 5) { $0.label == "Import Queue, 1 song" },
            "the queue named with one song")
        XCTAssertTrue(queue.staticTexts["Song Two"].disappears(within: 5), "Song Two off the list")
        XCTAssertTrue(queue.staticTexts["Song One"].exists, "Song One still listed")
        let stop = queue.buttons["Stop"]
        XCTAssertTrue(stop.exists, "Song One still importing")

        // Act: stop Song One
        stop.click()

        // Assert: stopped, kept to import again
        XCTAssertTrue(
            queue.staticTexts["Stopped. Your library is as it was."].appears(within: 10),
            "Song One stopped, the library as it was")
        XCTAssertTrue(queue.buttons["Import Again"].exists, "Import Again offered")
        XCTAssertFalse(
            app.buttons["Clear Finished"].exists, "no Clear Finished for a song stopped")
    }

    /// Stop stays in place, dimmed, as the song stops, so the row doesn't
    /// jump under the pointer.
    @MainActor
    func testStopStaysDimmedWhileTheSongStops() throws {
        // Arrange: Song One separating, slow to stop
        let app = FixtureLibrary(
            songs: [], imports: ["Song One"], importHolds: .slowToStop
        ).launch()
        let stop = app.importQueue.buttons["Stop"]
        XCTAssertTrue(stop.appears(within: 15), "Song One importing")

        // Act
        stop.click()

        // Assert
        XCTAssertTrue(
            app.importQueue.staticTexts["Stopping…"].appears(within: 5), "Song One stopping")
        XCTAssertTrue(stop.exists, "Stop in place")
        XCTAssertFalse(stop.isEnabled, "Stop dimmed")
    }

    /// Tracks an earlier build set aside as it separated a song again go
    /// to the Trash as the window opens, never deleted, and the window
    /// says so once. The app's only check that a window sweeps what
    /// earlier runs left; ImportSweepTests and ImportSweepRunTests pin the
    /// sweep's rules.
    @MainActor
    func testTracksAnEarlierBuildSetAsideGoToTheTrashAsTheWindowOpens() throws {
        // Arrange: an earlier build's tracks, set aside
        let fixture = FixtureLibrary(songs: ["Song A"], importHolds: .tracksSetAside)

        // Act: the window opens
        let app = fixture.launch()

        // Assert: said, by the name they have in the Trash
        let said = app.staticTexts.matching(
            .words(
                beginning:
                    "Tracks an interrupted import left are in the Trash, as “Earlier tracks of a song”"
            ))
        XCTAssertTrue(said.firstMatch.appears(within: 20), "the tracks in the Trash, said")
    }

    /// A song imports on while its window is minimized: the window's run
    /// ends only as the window closes. It pins what a person sees, not
    /// the fix: on macOS 27.2 minimizing doesn't call `onDisappear`, so
    /// the run ended there would pass too, and no way to keep a window
    /// open that does is known (a tab not chosen is untried). It fails
    /// only on a macOS whose minimizing calls it.
    @MainActor
    func testASongImportsOnWhileItsWindowIsMinimized() throws {
        // Arrange: Song One separating, for about six seconds
        let app = FixtureLibrary(
            songs: ["Song A"], imports: ["Song One"], importHolds: .slowSeparation
        ).launch()
        let stop = app.importQueue.buttons["Stop"]
        XCTAssertTrue(stop.appears(within: 15), "Song One importing")

        // Act: minimize the window, then bring it back
        app.typeKey("m", modifierFlags: .command)
        XCTAssertTrue(stop.satisfies(within: 5) { !$0.isHittable }, "the window minimized")
        let windowMenu = app.menuBars.menuBarItems["Window"]
        windowMenu.click()
        windowMenu.menuItems["Import"].click()

        // Assert: it went on, and finished
        XCTAssertTrue(
            app.importQueue.staticTexts["Imported"].appears(within: 30),
            "Song One imported, not stopped")
    }

    /// Closing the last window stops its import: with no window to show
    /// it, nothing is imported, so a window opened after the song would
    /// have finished doesn't list it.
    @MainActor
    func testClosingTheLastWindowStopsItsImport() throws {
        // Arrange: Song One separating, for about six seconds
        let app = FixtureLibrary(
            songs: ["Song A"], imports: ["Song One"], importHolds: .slowSeparation
        ).launch()
        XCTAssertTrue(app.importQueue.buttons["Stop"].appears(within: 15), "Song One importing")

        // Act: close the window; open another once Song One would be in
        app.typeKey("w", modifierFlags: .command)
        let closed = ContinuousClock.now
        XCTAssertTrue(app.windows.firstMatch.disappears(within: 5), "the last window closed")
        XCTAssertTrue(
            app.windows.firstMatch.staysAway(for: 10, since: closed), "none, as it would finish")
        app.typeKey("n", modifierFlags: .command)

        // Assert: the library as it was, its listing read afresh
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song A"].appears(within: 15), "the library listed")
        XCTAssertFalse(songs.staticTexts["Song One"].exists, "Song One not imported")
    }

    /// A window closed with songs in line imports none of them: its song
    /// waiting its turn leaves the line, so the next song of the window
    /// left separates at once. The window's row waiting its turn says so.
    @MainActor
    func testAWindowClosedWithSongsInLineImportsNone() throws {
        // Arrange: the first window holding Song One separating; a second
        // window's Song One in line behind it
        let app = FixtureLibrary(
            songs: ["Song A"], imports: ["Song One", "Song Two"], importHolds: .separation
        ).launch()
        XCTAssertTrue(app.importQueue.buttons["Stop"].appears(within: 15), "Song One separating")
        let second = openAnotherWindow(in: app)
        XCTAssertTrue(
            second.staticTexts.matching(Self.waitingForAnotherWindow).firstMatch.appears(
                within: 15),
            "the second window's song waiting its turn")

        // Act: close the second window, then stop the first's song
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).disappears(within: 5), "one window left")
        app.importQueue.buttons["Stop"].click()

        // Assert: the first window's next song separates, none in line before it
        XCTAssertTrue(
            app.importQueue.staticTexts.matching(Self.separating).firstMatch.appears(within: 15),
            "Song Two separating")
        XCTAssertFalse(
            app.staticTexts.matching(Self.waitingForAnotherWindow).firstMatch.exists,
            "no song in line from the window closed")
    }

    /// Import Again, on a song another window has since imported, asks
    /// first: the row turns into Separate Again, with its question.
    @MainActor
    func testImportAgainForASongAnotherWindowImportedAsksFirst() throws {
        // Arrange: the first window separating Song One, slowly; the
        // second's Song One stopped as it waited its turn
        let app = FixtureLibrary(
            songs: ["Song A"], imports: ["Song One"], importHolds: .slowSeparation
        ).launch()
        XCTAssertTrue(app.importQueue.buttons["Stop"].appears(within: 15), "Song One separating")
        let second = openAnotherWindow(in: app)
        XCTAssertTrue(
            second.staticTexts.matching(Self.waitingForAnotherWindow).firstMatch.appears(
                within: 15),
            "the second window's song waiting its turn")
        second.importQueue.buttons["Stop"].click()
        let importAgain = second.importQueue.buttons["Import Again"]
        XCTAssertTrue(importAgain.appears(within: 10), "stopped")
        XCTAssertTrue(
            app.windows.element(boundBy: 1).importQueue.staticTexts["Imported"].appears(
                within: 30),
            "the first window's Song One imported")

        // Act
        importAgain.click()

        // Assert
        XCTAssertTrue(
            app.staticTexts["Separate “Song One” again?"].appears(within: 5), "asked first")
        XCTAssertTrue(
            second.importQueue.buttons["Separate Again"].exists, "the row now Separate Again")
    }

    @MainActor
    func testTheEmptyImportScreenSaysWhatToDo() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act
        app.outlines["Songs"].staticTexts["Import"].click()

        // Assert: the button in the empty list, not doubled above it
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].appears(within: 10))
        XCTAssertEqual(app.buttons.matching(identifier: "Import Songs…").count, 1)
    }

    @MainActor
    func testALowQualitySourceIsFlaggedAndStillImported() throws {
        // Act
        let app = FixtureLibrary(songs: [], imports: ["Lo-fi Demo@22050"]).launch()

        // Assert
        let queue = app.importQueue
        XCTAssertTrue(queue.appears(within: 10))
        let note = queue.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH %@", "Recorded at 22.05 kHz"))
        XCTAssertTrue(note.firstMatch.appears(within: 10))
        XCTAssertTrue(queue.staticTexts["Imported"].appears(within: 30))
    }

    @MainActor
    func testAnotherRecordingOfASongsNameIsImportedBesideItAndNamed() throws {
        // Act: New Song in the library, and a shorter New Song to import
        let app = FixtureLibrary(songs: ["New Song"], imports: ["New Song"]).launch()

        // Assert: named where it went
        let queue = app.importQueue
        XCTAssertTrue(
            queue.staticTexts[
                "Imported as “New Song 2”, beside the New Song already in your library"
            ].appears(within: 30))
    }

    @MainActor
    func testAFileThatIsntAudioIsNotOfferedToImportAgain() throws {
        // Act
        let app = FixtureLibrary(songs: [], imports: ["Notes.pdf"]).launch()

        // Assert: why, and no way to try what can't work
        let queue = app.importQueue
        XCTAssertTrue(
            queue.staticTexts[
                "PracticeKit can't import this kind of file. Choose a song file (M4A, MP3, WAV, FLAC or AIFF) or a video (MOV or MP4)."
            ]
            .appears(within: 10))
        XCTAssertFalse(queue.buttons["Import Again"].exists)
    }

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

        // Assert: made again from the row's file, not asked for one
        XCTAssertFalse(app.dialogs.firstMatch.exists, "no Open panel")
        XCTAssertTrue(
            queue.staticTexts["Couldn't be read"].disappears(within: 10),
            "the song in line again")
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

extension ImportUITests {
    /// A row's words as its song waits for another window's to separate.
    fileprivate static var waitingForAnotherWindow: NSPredicate {
        .words(beginning: "Waiting for the song importing in another window")
    }

    /// A row's words as its song separates.
    fileprivate static var separating: NSPredicate {
        .words(beginning: "Separating the instruments")
    }

    /// Opens another window, in front, which queues its own copies of the
    /// songs the test imports, and returns it.
    @MainActor
    fileprivate func openAnotherWindow(in app: XCUIApplication) -> XCUIElement {
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).appears(within: 10), "a second window")
        return app.windows.element(boundBy: 0)
    }
}
