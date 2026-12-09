import XCTest

/// Choosing a song's tempo in Song Tempo: as found, a correction listed,
/// tapped along by key, typed as a tab prints it, or stepped a BPM at a
/// time.
final class TempoChoiceUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testSpacePlaysInSongTempoAndEscapeLeavesTheTempoAsItWas() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120()
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: play, to tap along: Space
        app.typeKey(" ", modifierFlags: [])

        // Assert: playing
        XCTAssertTrue(sheet.buttons["Pause"].waitForExistence(timeout: 5))

        // Act: choose Half
        sheet.chooseTempo("60 BPM, half: a slower count")

        // Assert: Half chosen
        XCTAssertTrue(sheet.buttons["Use 60 BPM"].waitForExistence(timeout: 5))

        // Act: leave: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: closed, the tempo as it was
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.songTempo(reading: "120 BPM, estimated").exists)
    }

    @MainActor
    func testATempoIsTappedByKeys() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120()

        // Act: open: Option-Command-B
        app.typeKey("b", modifierFlags: [.command, .option])

        // Assert: open, saying how to tap
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertTrue(sheet.radioButtons["Tempo, 120 BPM, as found"].exists)
        try app.auditAccessibility()

        // Act: tap at 50 BPM, near none of the tempos listed
        app.tapTempo(every: 1.2)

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
        XCTAssertTrue(app.songTempo(reading: bpm).waitForExistence(timeout: 5), bpm)
        XCTAssertFalse(sheet.exists)
    }

    @MainActor
    func testTapsCloseToATempoListedChooseIt() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120()
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: tap at 60 BPM, give or take a key's jitter: half the 120
        // found
        app.tapTempo(every: 1)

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
        let tempo = app.songTempo(reading: "Not found")
        XCTAssertTrue(tempo.waitForExistence(timeout: 10))

        // Act: open Song Tempo from the tempo's row
        tempo.click()

        // Assert: nothing to choose yet, and nothing to use until a tap
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertFalse(sheet.radioButtons.firstMatch.exists)
        XCTAssertFalse(sheet.buttons["Use Tempo"].isEnabled)
        XCTAssertTrue(sheet.buttons["Not Now"].exists)
        try app.auditAccessibility()

        // Act: tap along, 50 BPM
        app.tapTempo(every: 1.2)

        // Assert: the tempo tapped, ready to use
        let use = sheet.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Use '")).firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 5))
        XCTAssertTrue(use.isEnabled)
        XCTAssertNotEqual(use.label, "Use Tempo")
    }

    @MainActor
    func testATempoPrintedOnATabIsTyped() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: type 96
        sheet.typeTempo("96")

        // Assert: chosen, and the field's Return didn't use it
        XCTAssertTrue(sheet.buttons["Use 96 BPM"].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, 96 BPM, typed"].value as? Int, 1)

        // Act: use it: Return
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.songTempo(reading: "96 BPM").waitForExistence(timeout: 5))
    }

    @MainActor
    func testATypedTempoThatHalfGivesIsHalf() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act
        sheet.typeTempo("60")

        // Assert: Half chosen, and 60 isn't listed twice
        XCTAssertTrue(sheet.buttons["Use 60 BPM"].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, 60 BPM, half: a slower count"].value as? Int, 1)
        XCTAssertFalse(sheet.radioButtons["Tempo, 60 BPM, typed"].exists)
    }

    @MainActor
    func testATempoIsSteppedABPMAtATime() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: a BPM faster
        sheet.buttons["Raise Tempo"].click()

        // Assert
        XCTAssertTrue(sheet.buttons["Use 121 BPM"].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, 121 BPM, typed"].value as? Int, 1)

        // Act: back a BPM
        sheet.buttons["Lower Tempo"].click()

        // Assert: the tempo found, chosen again
        XCTAssertTrue(sheet.buttons["Sounds Right"].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, 120 BPM, as found"].value as? Int, 1)
    }
}
