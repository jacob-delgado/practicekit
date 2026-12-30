import XCTest

/// A song's tempo, its full speed: estimated as found until it sounds
/// right, and once corrected, the runs already kept at the old tempo
/// moving with it, in every window and a session under way.
final class TempoUITests: UITestCase {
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
        XCTAssertTrue(sheet.appears(within: 10))
        sheet.buttons["Sounds Right"].click()

        // Assert: confirmed, and kept when the song opens again
        XCTAssertTrue(app.songTempo(reading: "120 BPM").appears(within: 5))
        XCTAssertTrue(app.buttons["Change Tempo…"].exists)
        app.outlines["Songs"].staticTexts["Progress"].click()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        XCTAssertTrue(app.songTempo(reading: "120 BPM").appears(within: 10))
    }

    /// A song whose tempo import didn't find takes the tempo of the beats
    /// found in its drums as its own, estimated, so its tempo row, the
    /// speed's tempo and the bar's display say one tempo, and it is saved
    /// for everyone. While they are sought, the row says so, never "Not
    /// found", and offers no Set Tempo… to open a sheet they would change.
    @MainActor
    func testASongWithNoTempoFoundTakesItsBeatsTempo() throws {
        // Arrange: a song whose tempo wasn't found, its drums at 120, its
        // beats handed over late, as a long song's are
        let app = XCUIApplication()
        app.launchEnvironment["PRACTICEKIT_UI_TEST_BEATS"] = "late"
        _ = FixtureLibrary(songs: ["Song Parts"]).launch(app)

        // Act
        app.outlines["Songs"].staticTexts["Song Parts"].click()

        // Assert: what the row reads, in turn, until the beats' tempo, and
        // whether Set Tempo… is offered beside it: read again and again,
        // until the beats are found
        let row = app.staticTexts.matching(NSPredicate(format: "label == 'Song Tempo'")).firstMatch
        XCTAssertTrue(row.appears(within: 10))
        var read: [String] = []
        let found = "120 BPM, estimated"
        let deadline = Date.now + 30
        while Date.now < deadline, read.last != found {
            let line = row.value as? String ?? ""
            let reading = app.buttons["Set Tempo…"].exists ? line + ", Set Tempo…" : line
            if read.last != reading { read.append(reading) }
        }
        XCTAssertEqual(read, ["Finding the tempo…", found])

        // Assert: the beats' tempo, estimated, everywhere it shows
        XCTAssertTrue(app.buttons["Check Tempo…"].exists)
        XCTAssertTrue(app.staticTexts["about 120 BPM"].exists, "the speed's tempo")
        let display = app.groups["PlayerBar"].descendants(matching: .any).matching(
            NSPredicate(
                format: "label MATCHES %@ OR value MATCHES %@", Self.displayAt120,
                Self.displayAt120)
        ).firstMatch
        XCTAssertTrue(display.exists, "the bar's display")

        // Act: a tempo goal on it, from Today, which reads the journal
        app.outlines["Songs"].staticTexts["Today"].click()
        app.chooseSong("Song Parts")
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.radioButtons["Tempo"].appears(within: 5))
        app.popovers.radioButtons["Tempo"].click()

        // Assert: aimed at a BPM, as the tempo was saved, not only shown
        XCTAssertTrue(
            app.popovers.textFields["5 clean in a row at … BPM"].appears(within: 5),
            "the goal's tempo in BPM")
    }

    /// The bar's display with Song Parts open at 120 BPM, estimated: said
    /// "about" it, as the figure has no room for the word.
    private static let displayAt120 = "(?s)Song Parts.*about 120 BPM.*"

    @MainActor
    func testATempoCorrectedInOneWindowIsTheOtherWindowsToo() throws {
        // Arrange: Song 120 open in two windows
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120()
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).appears(within: 10))
        let front = app.windows.element(boundBy: 0)
        let back = app.windows.element(boundBy: 1)
        app.openSong120(in: front)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = front.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))

        // Act: halve it in the front window
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the window behind plays it at 60 too
        XCTAssertTrue(front.songTempo(reading: "60 BPM").appears(within: 5))
        XCTAssertTrue(back.songTempo(reading: "60 BPM").appears(within: 5))
    }

    @MainActor
    func testATempoCorrectedMidSessionMovesTheColdRunsTempo() throws {
        // Arrange: Song 120's cold run, clean at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].appears(within: 10), "the song at full speed")
        app.buttons["Clean"].click()
        let before = "Cold run: clean at full speed (about 120 BPM)"
        XCTAssertTrue(app.staticTexts[before].appears(within: 5), before)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))

        // Act
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the coach, then Session Saved, say the tempo kept, no
        // longer "about" it once corrected
        let said = "Cold run: clean at full speed (60 BPM)"
        XCTAssertTrue(app.staticTexts[said].appears(within: 5), said)
        app.stopSession()
        XCTAssertTrue(app.sheets.staticTexts["Clean at full speed (60 BPM)"].exists)
    }

    @MainActor
    func testDeleteInSongTempoCountsNoMiss() throws {
        // Arrange: after the cold run, two misses in a row, one short of
        // the coach's help
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["Miss"].appears(within: 10))
        app.buttons["Miss"].click()
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))

        // Act: Delete in the sheet, then close it
        app.typeKey(.delete, modifierFlags: [])
        sheet.buttons["Cancel"].click()

        // Assert: still two, so no help yet and the next miss is the third
        XCTAssertTrue(sheet.disappears(within: 5))
        XCTAssertTrue(app.buttons["I'm Stuck"].exists, "no help offered")
        XCTAssertFalse(app.staticTexts["Three misses in a row"].exists)
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Three misses in a row"].appears(within: 5))
    }

    @MainActor
    func testPlaybackKeysDontActOnTheSongBehindSongTempo() throws {
        // Arrange: a song with sections and no tempo, as no beats are
        // found in it, Song Tempo open over it
        let app = FixtureLibrary(songs: ["Song Parts Beatless"]).launch()
        app.outlines["Songs"].staticTexts["Song Parts Beatless"].click()
        XCTAssertTrue(app.buttons["Set Tempo…"].appears(within: 10))
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))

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
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 5))
        XCTAssertFalse(app.buttons["Stop Recording"].exists)
        XCTAssertFalse(app.buttons["Clear Loop"].exists)
        app.buttons["Show Mixer"].click()
        let mixer = app.scrollViews.containing(.radioGroup, identifier: "Drums speaker").firstMatch
        XCTAssertTrue(mixer.appears(within: 5))
        mixer.scroll(byDeltaX: 0, deltaY: -3_000)
        let wholeSong = app.radioButtons.matching(
            NSPredicate(format: "label == 'Pick out a range, Everything' AND value == 1"))
        XCTAssertTrue(wholeSong.firstMatch.appears(within: 5))
    }

    /// The Playback menu's items for the song in front, each offered with
    /// the song open, no loop set, at full speed and in its own key.
    private static let songsPlaybackItems = [
        "Record", "Set Loop Start", "Set Loop End", "Next Section", "Previous Section",
        "Slower", "Faster", "Key Down", "Key Up", "No Guitar",
    ]

    /// The Song menu's items that open a sheet over the song.
    private static let songsSheetItems = ["Song Tempo…", "Tuning and Capo…"]

    /// The View menu's items that show the song's lanes and panels, or
    /// zoom its waveform.
    private static let songsViewItems = [
        "Show Each Instrument", "Show Chords", "Show Tab", "Show Notes", "Show Lyrics", "Zoom In",
        "Zoom Out", "Whole Song",
    ]

    /// Under the player's own sheet the Playback, View and Song menus'
    /// items for the song behind it are dimmed, as their keys don't reach it
    /// there (`TempoUITests.testPlaybackKeysDontActOnTheSongBehindSongTempo`).
    @MainActor
    func testThePlaybackMenuDimsTheSongsItemsUnderSongTempo() throws {
        // Arrange: a song with sections and no tempo open
        let app = FixtureLibrary(songs: ["Song Parts Beatless"]).launch()
        app.outlines["Songs"].staticTexts["Song Parts Beatless"].click()
        XCTAssertTrue(app.buttons["Set Tempo…"].appears(within: 10))

        // Act: the menus with the song in front
        let withTheSong = app.enabledItems(in: "Playback", of: Self.songsPlaybackItems)
        let viewedWithTheSong = app.enabledItems(in: "View", of: Self.songsViewItems)
        let sheetsWithTheSong = app.enabledItems(in: "Song", of: Self.songsSheetItems)

        // Assert: each offered
        XCTAssertEqual(withTheSong, Self.songsPlaybackItems, "Playback's offered")
        XCTAssertEqual(viewedWithTheSong, Self.songsViewItems, "View's offered")
        XCTAssertEqual(sheetsWithTheSong, Self.songsSheetItems, "Song's sheets offered")

        // Act: the menus with Song Tempo open over the song
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))
        let underTheSheet = app.enabledItems(in: "Playback", of: Self.songsPlaybackItems)
        let viewedUnderTheSheet = app.enabledItems(in: "View", of: Self.songsViewItems)
        let sheetsUnderTheSheet = app.enabledItems(in: "Song", of: Self.songsSheetItems)

        // Assert: each dimmed
        XCTAssertEqual(underTheSheet, [], "Playback's dimmed")
        XCTAssertEqual(viewedUnderTheSheet, [], "View's dimmed")
        XCTAssertEqual(sheetsUnderTheSheet, [], "Song's sheets dimmed")
        sheet.buttons["Not Now"].click()
    }

    @MainActor
    func testHalvingASongsTempoMovesItsRunsAndTheChartsFullSpeed() throws {
        // Arrange: five clean in a row at 120, the tempo found, after a
        // clean cold run
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        let today = Date.now.formatted(.dateTime.month().day())
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "its tempo known")
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))

        // Act
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the song's tempo is 60, and so are its runs, which are
        // still full speed
        XCTAssertTrue(app.songTempo(reading: "60 BPM").appears(within: 5))
        app.outlines["Songs"].staticTexts["Progress"].click()
        let title = "Fastest 5 clean runs in a row: Song 120"
        XCTAssertTrue(app.staticTexts[title].appears(within: 10))
        XCTAssertTrue(
            app.staticTexts["First held at full speed today."].exists, "the day it was first held")
        let chart = app.descendants(matching: .any)["Chart: \(title)"]
        chart.hover()
        let note = "Pointed at \(today): 5 clean runs in a row at 60 BPM; cold run clean at 60 BPM"
        XCTAssertTrue(chart.descendants(matching: .any)[note].appears(within: 5), note)
    }

    @MainActor
    func testTheNoteSaysWhatAChoiceMovesOnceTheRunsAreCounted() throws {
        // Arrange: a clean cold run and five clean in a row at 120, the
        // tempo found
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "its tempo known")
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))

        // Act
        sheet.chooseTempo(Song120Tempo.half)

        // Assert: counted in parts after the sheet opened, the note gives
        // the numbers
        let said =
            "Nothing is lost: your best clean run, 120 BPM, becomes 60 BPM, still 100% of full "
            + "speed."
        let note = sheet.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", said, said)
        ).firstMatch
        XCTAssertTrue(note.appears(within: 10), said)
    }

    @MainActor
    func testUndoPutsAChangedTempoAndItsRunsBack() throws {
        // Arrange: Song 120 halved
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()
        XCTAssertTrue(app.songTempo(reading: "60 BPM").appears(within: 5))

        // Act: Edit › Undo
        app.menuBars.menuBarItems["Edit"].click()
        // By its action: the menu shows "Undo Change Song Tempo", but its
        // accessibility title stays "Undo".
        app.menuItems["undo:"].click()

        // Assert: estimated at 120 again
        XCTAssertTrue(app.songTempo(reading: Song120Tempo.found).appears(within: 5))

        // Act: Redo
        app.typeKey("z", modifierFlags: [.command, .shift])

        // Assert
        XCTAssertTrue(app.songTempo(reading: "60 BPM").appears(within: 5))
    }
}
