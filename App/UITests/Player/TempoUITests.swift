import XCTest

/// A song's tempo, its full speed: estimated as found until it looks
/// right, and corrected by halving or tapping along, with the runs already
/// kept at the old tempo moving with it.
final class TempoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Opens Song 120, whose tempo was found on import, in the player of
    /// `window` (the app's front window by default).
    @MainActor
    @discardableResult
    private func openSong(_ app: XCUIApplication, in window: XCUIElement? = nil) -> XCUIElement {
        let window = window ?? app.windows.firstMatch
        window.outlines["Songs"].staticTexts["Song 120"].click()
        let tempo = tempo("120 BPM, estimated", in: window)
        XCTAssertTrue(tempo.waitForExistence(timeout: 10))
        return tempo
    }

    /// Presses T ten times, `seconds` apart on a clock rather than after
    /// each key: a key's delivery stalls now and then, and the taps after
    /// a stall catch up, so enough gaps still agree.
    @MainActor
    private func tap(every seconds: TimeInterval, in app: XCUIApplication) {
        let start = Date.now
        for beat in 0..<10 {
            Thread.sleep(until: start + Double(beat) * seconds)
            app.typeKey("t", modifierFlags: [])
        }
    }

    /// Chooses the tempo `line` reads in Song Tempo ("60 BPM, half: a
    /// slower count") by its circle, where a person clicks: a grouped
    /// form's radio row is as wide as the box, and its middle, between the
    /// words and the circle, chooses nothing.
    @MainActor
    private func choose(_ line: String, in sheet: XCUIElement) {
        let row = sheet.radioButtons["Tempo, \(line)"]
        row.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: -8, dy: 0)).click()
    }

    /// The song's tempo in `scope`, once it reads `line`: "120 BPM".
    @MainActor
    private func tempo(_ line: String, in scope: XCUIElement) -> XCUIElement {
        scope.buttons.matching(
            NSPredicate(format: "label == 'Song Tempo' AND value == %@", line)
        ).firstMatch
    }

    @MainActor
    func testAFoundTempoIsEstimatedUntilItSoundsRight() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()

        // Act: open the song
        openSong(app)

        // Assert: estimated, with the way to confirm it
        XCTAssertTrue(app.buttons["Tempo Sounds Right"].exists)
        try app.auditAccessibility()

        // Act: confirm
        app.buttons["Tempo Sounds Right"].click()

        // Assert: confirmed, and kept when the song opens again
        XCTAssertTrue(tempo("120 BPM", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Tempo Sounds Right"].exists)
        app.outlines["Songs"].staticTexts["Progress"].click()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        XCTAssertTrue(tempo("120 BPM", in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    func testSpacePlaysInSongTempoAndEscapeLeavesTheTempoAsItWas() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        openSong(app)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: play, to tap along: Space
        app.typeKey(" ", modifierFlags: [])

        // Assert: playing
        XCTAssertTrue(sheet.buttons["Pause"].waitForExistence(timeout: 5))

        // Act: choose Half
        choose("60 BPM, half: a slower count", in: sheet)

        // Assert: Half chosen
        XCTAssertTrue(sheet.buttons["Use 60 BPM"].waitForExistence(timeout: 5))

        // Act: leave: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: closed, the tempo as it was
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(tempo("120 BPM, estimated", in: app).exists)
    }

    @MainActor
    func testATempoIsTappedByKeys() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        openSong(app)

        // Act: open: Option-Command-B
        app.typeKey("b", modifierFlags: [.command, .option])

        // Assert: open, saying how to tap
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertTrue(sheet.radioButtons["Tempo, 120 BPM, as found"].exists)
        try app.auditAccessibility()

        // Act: tap at 50 BPM, near none of the tempos listed
        tap(every: 1.2, in: app)

        // Assert: tapped at about 50, and chosen to use
        let tapped = sheet.radioButtons.matching(NSPredicate(format: "label ENDSWITH ', tapped'"))
        XCTAssertTrue(tapped.firstMatch.waitForExistence(timeout: 5))
        let use = sheet.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Use '")).firstMatch
        XCTAssertTrue(use.exists)
        let bpm = String(use.label.dropFirst("Use ".count))
        let tappedBPM = try XCTUnwrap(Double(bpm.dropLast(" BPM".count)), bpm)
        XCTAssertEqual(tappedBPM, 50, accuracy: 4, "a key's delivery jitters a little")

        // Act: use it: Return
        app.typeKey(.return, modifierFlags: [])

        // Assert: the song's tempo, confirmed
        XCTAssertTrue(tempo(bpm, in: app).waitForExistence(timeout: 5), bpm)
        XCTAssertFalse(sheet.exists)
    }

    @MainActor
    func testATempoCantBeCorrectedWhileTheJournalIsntOpen() throws {
        // Arrange: the runs at the old tempo couldn't move with a new one
        var library = FixtureLibrary(songs: ["Song 120"])
        library.journalWontOpen = true
        let app = library.launch()
        openSong(app)

        // Act
        app.typeKey("b", modifierFlags: [.command, .option])

        // Assert: no correction or tap to choose, saying why with the way
        // to the library folder; the tempo found can still be kept
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertFalse(sheet.radioButtons["Tempo, 60 BPM, half: a slower count"].isEnabled)
        XCTAssertFalse(sheet.buttons["Tap Tempo"].isEnabled)
        XCTAssertTrue(
            sheet.staticTexts[
                "Your practice journal didn't open, so the tempo can't change yet."
            ].exists)
        XCTAssertTrue(sheet.buttons["Choose Library Folder…"].isEnabled)
        XCTAssertTrue(sheet.buttons["Sounds Right"].isEnabled)
        try app.auditAccessibility()
    }

    @MainActor
    func testTapsCloseToATempoListedChooseIt() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        openSong(app)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: tap at 60 BPM, give or take a key's jitter: half the 120
        // found
        tap(every: 1, in: app)

        // Assert: Half chosen, not a tapped tempo beside it
        let half = "60 BPM, half: a slower count"
        XCTAssertTrue(sheet.staticTexts["Your taps match \(half)."].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, \(half)"].value as? Int, 1)
        XCTAssertFalse(
            sheet.radioButtons.matching(NSPredicate(format: "label ENDSWITH ', tapped'"))
                .firstMatch.exists)
        XCTAssertTrue(sheet.buttons["Use 60 BPM"].exists)
    }

    @MainActor
    func testASongWithNoTempoIsGivenOneByTapping() throws {
        // Arrange: a song whose tempo wasn't found
        let app = FixtureLibrary(songs: ["Song Parts"]).launch()
        app.outlines["Songs"].staticTexts["Song Parts"].click()
        let tempo = tempo("Not found", in: app)
        XCTAssertTrue(tempo.waitForExistence(timeout: 10))

        // Act: open Song Tempo from the tempo's row
        tempo.click()

        // Assert: nothing to choose yet, and nothing to use until a tap
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertFalse(sheet.radioButtons.firstMatch.exists)
        XCTAssertFalse(sheet.buttons["Use Tapped Tempo"].isEnabled)
        XCTAssertTrue(sheet.buttons["Not Now"].exists)
        try app.auditAccessibility()

        // Act: tap along, 50 BPM
        tap(every: 1.2, in: app)

        // Assert: the tempo tapped, ready to use
        let use = sheet.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Use '")).firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 5))
        XCTAssertTrue(use.isEnabled)
        XCTAssertNotEqual(use.label, "Use Tapped Tempo")
    }

    @MainActor
    func testATempoCorrectedInOneWindowIsTheOtherWindowsToo() throws {
        // Arrange: Song 120 open in two windows
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        openSong(app)
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).waitForExistence(timeout: 10))
        let front = app.windows.element(boundBy: 0)
        let back = app.windows.element(boundBy: 1)
        openSong(app, in: front)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = front.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: halve it in the front window
        choose("60 BPM, half: a slower count", in: sheet)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the window behind plays it at 60 too
        XCTAssertTrue(tempo("60 BPM", in: front).waitForExistence(timeout: 5))
        XCTAssertTrue(tempo("60 BPM", in: back).waitForExistence(timeout: 5))
    }

    @MainActor
    func testATempoCorrectedMidSessionMovesTheColdRunsTempo() throws {
        // Arrange: Song 120's cold run, clean at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].waitForExistence(timeout: 10), "the song at full speed")
        app.buttons["It Was Clean"].click()
        let before = "Cold run: clean at full speed (120 BPM)"
        XCTAssertTrue(app.staticTexts[before].waitForExistence(timeout: 5), before)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act
        choose("60 BPM, half: a slower count", in: sheet)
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
        XCTAssertTrue(app.buttons["It Wasn't"].waitForExistence(timeout: 10))
        app.buttons["It Wasn't"].click()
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
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        openSong(app)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: Record, Slower and Set Loop Start's keys, then close it
        for key in ["r", "-", "["] { app.typeKey(key, modifierFlags: []) }
        sheet.buttons["Cancel"].click()

        // Assert: not recording, at full speed, with no loop
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Stop Recording"].exists)
        XCTAssertFalse(app.buttons["Clear Loop"].exists)
    }

    @MainActor
    func testHalvingASongsTempoMovesItsRunsAndTheChartsFullSpeed() throws {
        // Arrange: five clean in a row at 120, the tempo found, after a
        // clean cold run
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        let today = Date.now.formatted(.dateTime.month().day())
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10), "its tempo known")
        app.buttons["It Was Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()
        openSong(app).click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act
        choose("60 BPM, half: a slower count", in: sheet)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the song's tempo is 60, and so are its runs, which are
        // still full speed
        XCTAssertTrue(tempo("60 BPM", in: app).waitForExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Progress"].click()
        let title = "Best tempo for 5 clean in a row: Song 120"
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Full speed, 5 clean in a row since today."].exists)
        let chart = app.descendants(matching: .any)["Chart: \(title)"]
        chart.hover()
        let note = "Pointed at \(today): 60 BPM; cold run clean at 60 BPM"
        XCTAssertTrue(chart.descendants(matching: .any)[note].waitForExistence(timeout: 5), note)
    }
}
