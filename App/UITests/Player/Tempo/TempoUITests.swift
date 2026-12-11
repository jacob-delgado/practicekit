import XCTest

/// A song's tempo, its full speed: estimated as found until it sounds
/// right, and once corrected, the runs already kept at the old tempo
/// moving with it, in every window and a session under way.
final class TempoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAFoundTempoIsEstimatedUntilItSoundsRight() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()

        // Act: open the song
        let check = app.openSong120()

        // Assert: estimated, with the way to check it, and the speed's
        // tempo "about" it
        XCTAssertTrue(check.exists)
        XCTAssertTrue(app.staticTexts["about 120 BPM"].exists)
        try app.auditAccessibility()

        // Act: check it, and keep it
        check.click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        sheet.buttons["Sounds Right"].click()

        // Assert: confirmed, and kept when the song opens again
        XCTAssertTrue(app.songTempo(reading: "120 BPM").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Change Tempo…"].exists)
        app.outlines["Songs"].staticTexts["Progress"].click()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        XCTAssertTrue(app.songTempo(reading: "120 BPM").waitForExistence(timeout: 10))
    }

    @MainActor
    func testATempoCantBeCorrectedWhileTheJournalIsntOpen() throws {
        // Arrange: the runs at the old tempo couldn't move with a new one
        var library = FixtureLibrary(songs: ["Song 120"])
        library.journalWontOpen = true
        let app = library.launch()
        app.openSong120()

        // Act
        app.typeKey("b", modifierFlags: [.command, .option])

        // Assert: no correction to choose, saying why with the way to the
        // library folder; the tempo found can still be checked by tapping
        // and kept
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertFalse(sheet.radioButtons["Tempo, \(Song120Tempo.half)"].isEnabled)
        XCTAssertTrue(sheet.buttons["Tap Tempo"].isEnabled)
        let why =
            "Your practice journal couldn't open, so you can confirm this tempo but not "
            + "change it. Choosing your library folder again usually fixes it."
        // A query by its words: an identifier is at most 128 characters.
        let warning = sheet.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", why, why))
        XCTAssertTrue(warning.firstMatch.exists, why)
        XCTAssertTrue(sheet.buttons["Choose Library Folder…"].isEnabled)
        XCTAssertTrue(sheet.buttons["Sounds Right"].isEnabled)
        try app.auditAccessibility()
    }

    @MainActor
    func testATempoCorrectedInOneWindowIsTheOtherWindowsToo() throws {
        // Arrange: Song 120 open in two windows
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120()
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).waitForExistence(timeout: 10))
        let front = app.windows.element(boundBy: 0)
        let back = app.windows.element(boundBy: 1)
        app.openSong120(in: front)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = front.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: halve it in the front window
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the window behind plays it at 60 too
        XCTAssertTrue(front.songTempo(reading: "60 BPM").waitForExistence(timeout: 5))
        XCTAssertTrue(back.songTempo(reading: "60 BPM").waitForExistence(timeout: 5))
    }

    @MainActor
    func testATempoCorrectedMidSessionMovesTheColdRunsTempo() throws {
        // Arrange: Song 120's cold run, clean at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].waitForExistence(timeout: 10), "the song at full speed")
        app.buttons["Clean"].click()
        let before = "Cold run: clean at full speed (120 BPM)"
        XCTAssertTrue(app.staticTexts[before].waitForExistence(timeout: 5), before)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the coach, then Session Saved, say the tempo kept
        let said = "Cold run: clean at full speed (60 BPM)"
        XCTAssertTrue(app.staticTexts[said].waitForExistence(timeout: 5), said)
        app.stopSession()
        XCTAssertTrue(app.sheets.staticTexts["Clean at full speed (60 BPM)"].exists)
    }

    @MainActor
    func testDeleteInSongTempoCountsNoMiss() throws {
        // Arrange: after the cold run, two misses in a row, one short of
        // the coach's help
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 10))
        app.buttons["Miss"].click()
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: Delete in the sheet, then close it
        app.typeKey(.delete, modifierFlags: [])
        sheet.buttons["Cancel"].click()

        // Assert: still two, so the next miss is the third
        XCTAssertFalse(app.staticTexts["Three misses in a row"].waitForExistence(timeout: 2))
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Three misses in a row"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testPlaybackKeysDontActOnTheSongBehindSongTempo() throws {
        // Arrange: a song with sections, Song Tempo open over it
        let app = FixtureLibrary(songs: ["Song Parts"]).launch()
        app.outlines["Songs"].staticTexts["Song Parts"].click()
        XCTAssertTrue(app.buttons["Set Tempo…"].waitForExistence(timeout: 10))
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: Record, Slower, Set Loop Start, Loop Section, Next Section
        // and Pick Out a Range's Lows keys, then close it
        for key in ["r", "-", "["] { app.typeKey(key, modifierFlags: []) }
        app.typeKey("l", modifierFlags: .command)
        app.typeKey(.rightArrow, modifierFlags: [.command, .option])
        app.typeKey("1", modifierFlags: [.command, .control])
        sheet.buttons["Not Now"].click()

        // Assert: not recording, at full speed, with no loop, the whole
        // song heard (at the mixer's end, which the form draws only in
        // view)
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Stop Recording"].exists)
        XCTAssertFalse(app.buttons["Clear Loop"].exists)
        app.buttons["Show Mixer"].click()
        let mixer = app.scrollViews.containing(.radioGroup, identifier: "Drums speaker").firstMatch
        XCTAssertTrue(mixer.waitForExistence(timeout: 5))
        mixer.scroll(byDeltaX: 0, deltaY: -3_000)
        let wholeSong = app.radioButtons.matching(
            NSPredicate(format: "label == 'Pick out a range, Everything' AND value == 1"))
        XCTAssertTrue(wholeSong.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testHalvingASongsTempoMovesItsRunsAndTheChartsFullSpeed() throws {
        // Arrange: five clean in a row at 120, the tempo found, after a
        // clean cold run
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        let today = Date.now.formatted(.dateTime.month().day())
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10), "its tempo known")
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the song's tempo is 60, and so are its runs, which are
        // still full speed
        XCTAssertTrue(app.songTempo(reading: "60 BPM").waitForExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Progress"].click()
        let title = "Fastest 5 clean runs in a row: Song 120"
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Full speed, 5 clean in a row since today."].exists)
        let chart = app.descendants(matching: .any)["Chart: \(title)"]
        chart.hover()
        let note = "Pointed at \(today): 5 clean runs in a row at 60 BPM; cold run clean at 60 BPM"
        XCTAssertTrue(chart.descendants(matching: .any)[note].waitForExistence(timeout: 5), note)
    }

    @MainActor
    func testUndoPutsAChangedTempoAndItsRunsBack() throws {
        // Arrange: Song 120 halved
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()
        XCTAssertTrue(app.songTempo(reading: "60 BPM").waitForExistence(timeout: 5))

        // Act: Edit › Undo
        app.menuBars.menuBarItems["Edit"].click()
        // By its action: the menu shows "Undo Change Song Tempo", but its
        // accessibility title stays "Undo".
        app.menuItems["undo:"].click()

        // Assert: estimated at 120 again
        XCTAssertTrue(app.songTempo(reading: Song120Tempo.found).waitForExistence(timeout: 5))

        // Act: Redo
        app.typeKey("z", modifierFlags: [.command, .shift])

        // Assert
        XCTAssertTrue(app.songTempo(reading: "60 BPM").waitForExistence(timeout: 5))
    }
}
