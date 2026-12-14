import XCTest

final class ImportUITests: UITestCase {
    @MainActor
    func testAQueuedSongIsImportedIntoTheLibrary() throws {
        // Act
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()

        // Assert
        let queue = app.importQueue
        XCTAssertTrue(queue.appears(within: 10))
        XCTAssertTrue(queue.staticTexts["Imported"].appears(within: 30))
        XCTAssertTrue(app.outlines["Songs"].staticTexts["New Song"].appears(within: 10))
    }

    @MainActor
    func testAnImportedSongOpensInThePlayer() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let song = app.outlines["Songs"].staticTexts["New Song"]
        XCTAssertTrue(song.satisfies(within: 30) { $0.isHittable })

        // Act
        song.click()

        // Assert
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
    }

    @MainActor
    func testTheImportScreenPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], imports: ["New Song"]).launch()
        let queue = app.importQueue
        XCTAssertTrue(queue.staticTexts["Imported"].appears(within: 30))

        // Act & Assert
        try app.auditAccessibility()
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
    func testASongInTheLibraryCanBeSeparatedAgainAndFinishedSongsCleared() throws {
        // Arrange: the file is as long as the song in the library, so it is it
        let app = FixtureLibrary(songs: ["New Song"], imports: ["New Song+4"]).launch()
        let queue = app.importQueue
        XCTAssertTrue(queue.staticTexts["Already in your library"].appears(within: 30))

        // Act: separate it again, as asked, then clear the finished songs
        queue.buttons["Separate Again"].click()
        let replace = app.sheets.buttons["Separate Again"]
        XCTAssertTrue(replace.appears(within: 5))
        replace.click()
        let againImported = queue.staticTexts["Imported"].appears(within: 30)
        app.buttons["Clear Finished"].click()

        // Assert
        XCTAssertTrue(againImported)
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].appears(within: 5))
    }

    @MainActor
    func testImportingASongAgainAsksBeforeReplacingItsTracks() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["New Song"], imports: ["New Song+4"]).launch()
        let queue = app.importQueue
        XCTAssertTrue(queue.staticTexts["Already in your library"].appears(within: 30))

        // Act: asked, then cancelled
        queue.buttons["Separate Again"].click()
        let asked = app.sheets.staticTexts["Separate “New Song” again?"].appears(within: 5)
        app.sheets.buttons["Cancel"].click()

        // Assert: the song left as it was
        XCTAssertTrue(asked)
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))
        XCTAssertTrue(queue.staticTexts["Already in your library"].exists)
    }

    @MainActor
    func testAnImportedSongIsRemovedFromTheListNotTheLibrary() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let queue = app.importQueue
        XCTAssertTrue(queue.staticTexts["Imported"].appears(within: 30))
        let offeredAgain =
            queue.buttons["Import Again"].exists || queue.buttons["Separate Again"].exists

        // Act
        queue.buttons["Remove from List"].click()

        // Assert: never offered again, as it would be made the same; off
        // the list, and still in the library
        XCTAssertFalse(offeredAgain)
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].appears(within: 5))
        XCTAssertTrue(app.outlines["Songs"].staticTexts["New Song"].exists)
    }

    @MainActor
    func testASongWaitingItsTurnCanBeLeftOut() throws {
        // Arrange: Song One holds separating, so Song Two waits
        let app = FixtureLibrary(
            songs: [], imports: ["Song One", "Song Two"], importHolds: .separation
        ).launch()
        let queue = app.importQueue
        let leaveOut = queue.buttons["Don't Import"]
        XCTAssertTrue(leaveOut.appears(within: 10))

        // Act
        leaveOut.click()

        // Assert: off the list, and the song importing carries on
        XCTAssertTrue(queue.staticTexts["Song Two"].disappears(within: 5))
        XCTAssertTrue(queue.staticTexts["Song One"].exists)
        XCTAssertTrue(queue.buttons["Stop"].exists)
    }

    /// The queue's name says how many songs it holds, as VoiceOver said
    /// of the list it was, and follows a song left out.
    @MainActor
    func testTheQueueSaysHowManySongsItHolds() throws {
        // Arrange: Song One holds separating, so Song Two waits
        let app = FixtureLibrary(
            songs: [], imports: ["Song One", "Song Two"], importHolds: .separation
        ).launch()
        let queue = app.importQueue
        let leaveOut = queue.buttons["Don't Import"]
        XCTAssertTrue(leaveOut.appears(within: 10))
        let named = queue.label

        // Act
        leaveOut.click()

        // Assert
        XCTAssertEqual(named, "Import Queue, 2 songs")
        XCTAssertTrue(queue.satisfies(within: 5) { $0.label == "Import Queue, 1 song" })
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

    @MainActor
    func testTheModelDownloadCanBePausedAndResumed() throws {
        // Arrange: the model downloads until it is paused
        let app = FixtureLibrary(songs: ["Song A"], importHolds: .modelDownload).launch()
        app.outlines["Songs"].staticTexts["Import"].click()
        let pause = app.buttons["Pause Download"]
        XCTAssertTrue(pause.appears(within: 10))

        // Act: pause
        pause.click()

        // Assert: paused, to carry on from there
        let resume = app.buttons["Resume Download"]
        XCTAssertTrue(resume.appears(within: 5))

        // Act: resume
        resume.click()

        // Assert: downloading again
        XCTAssertTrue(pause.appears(within: 5))
    }

    /// The model is the app's, not a window's: one download, which Pause
    /// in any window pauses. SeparationModelTests and
    /// ImportRunnerModelTests pin how windows share it.
    @MainActor
    func testPausingTheModelDownloadInOneWindowPausesItInEvery() throws {
        // Arrange: downloading, shown in the first window, then a second
        let app = FixtureLibrary(songs: ["Song A"], importHolds: .modelDownload).launch()
        app.outlines["Songs"].staticTexts["Import"].click()
        XCTAssertTrue(app.buttons["Pause Download"].appears(within: 10))
        let (front, back) = openSecondWindow(in: app)
        front.outlines["Songs"].staticTexts["Import"].click()
        let pause = front.buttons["Pause Download"]
        XCTAssertTrue(pause.appears(within: 10))

        // Act
        pause.click()

        // Assert
        XCTAssertTrue(back.buttons["Resume Download"].appears(within: 5))
    }

    @MainActor
    func testWhatAnalysisFoundIsShownWithTheSong() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let queue = app.importQueue

        // Act
        XCTAssertTrue(queue.staticTexts["Imported"].appears(within: 30))

        // Assert: found, not "so far", once imported; pitch, not tuning,
        // "A = 440 Hz" held together by spaces that don't break
        let found = queue.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH 'Found: ' AND value CONTAINS %@",
                "standard pitch (A\u{00A0}=\u{00A0}440\u{00A0}Hz)"))
        XCTAssertTrue(found.firstMatch.appears(within: 5))
    }

    @MainActor
    func testAnImportedSongsInstrumentsCanBeHeardOneByOne() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let listen = app.buttons["Listen to Drums of New Song"]
        XCTAssertTrue(listen.appears(within: 30))

        // Act
        listen.click()

        // Assert
        XCTAssertTrue(app.buttons["Stop Drums"].appears(within: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "stem-preview"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()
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
