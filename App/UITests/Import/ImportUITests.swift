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

        // Assert: found, not "so far", once imported; pitch, not tuning,
        // "A = 440 Hz" held together by spaces that don't break
        let found = queue.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH 'Found: ' AND value CONTAINS %@",
                "standard pitch (A\u{00A0}=\u{00A0}440\u{00A0}Hz)"))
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
        XCTAssertTrue(queue.staticTexts["Stopped"].appears(within: 10), "Song One stopped")
        XCTAssertTrue(queue.buttons["Import Again"].exists, "Import Again offered")
        XCTAssertFalse(
            app.buttons["Clear Finished"].exists, "no Clear Finished for a song stopped")
    }

    /// A song's tracks that a crash caught aside as an earlier run
    /// separated it again are put back as the window opens, so the song
    /// plays. The app's only check that a window sweeps what earlier runs
    /// left; ImportStagingTests pins the sweep's rules.
    @MainActor
    func testTracksAnEarlierRunLeftAsideAreBackAsTheWindowOpens() throws {
        // Arrange: an earlier run's crash caught Song Caught's tracks aside
        let fixture = FixtureLibrary(songs: ["Song A"], importHolds: .tracksCaughtAside)

        // Act: the window opens, and the song is chosen
        let app = fixture.launch()
        let song = app.outlines["Songs"].staticTexts["Song Caught"]
        XCTAssertTrue(song.appears(within: 20), "Song Caught listed")
        song.click()

        // Assert: whole, so it plays
        XCTAssertTrue(app.buttons["Show Mixer"].appears(within: 10), "Song Caught plays")
        XCTAssertFalse(app.staticTexts["Can't Play This Song"].exists, "its tracks back")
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

extension XCUIApplication {
    /// The import queue, whose name goes on to say how many songs it holds.
    fileprivate var importQueue: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Import Queue'"))
            .firstMatch
    }
}
