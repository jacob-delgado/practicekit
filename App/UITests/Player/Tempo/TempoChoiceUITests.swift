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
        // A key typed as the sheet slides in reaches the window behind it.
        let focused = expectation(
            for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: sheet)
        wait(for: [focused], timeout: 5)

        // Act: play, to tap along: Space
        app.typeKey(" ", modifierFlags: [])

        // Assert: playing
        XCTAssertTrue(sheet.buttons["Pause"].waitForExistence(timeout: 5))

        // Act: choose Half
        sheet.chooseTempo(Song120Tempo.half)

        // Assert: Half chosen
        XCTAssertTrue(sheet.buttons["Use 60 BPM"].waitForExistence(timeout: 5))

        // Act: leave: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: closed, the tempo as it was
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.songTempo(reading: Song120Tempo.found).exists)
    }

    @MainActor
    func testATappedTempoNothingListedGivesIsYoursToChoose() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120()

        // Act: open: Option-Command-B
        app.typeKey("b", modifierFlags: [.command, .option])

        // Assert: open, the tempo found chosen
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertEqual(sheet.radioButtons["Tempo, \(Song120Tempo.found)"].value as? Int, 1)
        try app.auditAccessibility()

        // Act: tap at 50 BPM, near none of the tempos listed
        app.tapTempo(every: 1.2)

        // Assert: tapped at about 50, as your own, but taps rush, so not
        // chosen until it is
        let yours = sheet.radioButtons.matching(NSPredicate(format: "label ENDSWITH ', your own'"))
            .firstMatch
        XCTAssertTrue(yours.waitForExistence(timeout: 5))
        XCTAssertEqual(yours.value as? Int, 0)
        XCTAssertTrue(sheet.buttons["Keep 120 BPM"].exists)
        let tappedLine = String(yours.label.dropFirst("Tempo, ".count).dropLast(", your own".count))
        let tappedBPM = try XCTUnwrap(Double(tappedLine.dropLast(" BPM".count)), tappedLine)
        XCTAssertEqual(tappedBPM, 50, accuracy: 4, "a key's delivery jitters a little")

        // Act: choose it, then use it: Return
        sheet.chooseTempo("\(tappedLine), your own")
        XCTAssertTrue(sheet.buttons["Use \(tappedLine)"].waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])

        // Assert: the song's tempo, confirmed
        XCTAssertTrue(app.songTempo(reading: tappedLine).waitForExistence(timeout: 5), tappedLine)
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

        // Assert: Half chosen, and no tempo of your own beside it
        XCTAssertTrue(
            sheet.staticTexts[
                "Your taps match 60 BPM, half. Sure that's every beat, not just the snare?"
            ].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, \(Song120Tempo.half)"].value as? Int, 1)
        XCTAssertTrue(sheet.tempoRow("Your own: tap along, or type a tab's tempo below").exists)
        XCTAssertTrue(sheet.buttons["Use 60 BPM"].exists)
    }

    @MainActor
    func testASongWithNoTempoIsGivenOneByTapping() throws {
        // Arrange: a song whose tempo wasn't found
        let app = FixtureLibrary(songs: ["Song Parts"]).launch()
        app.outlines["Songs"].staticTexts["Song Parts"].click()
        XCTAssertTrue(app.songTempo(reading: "Not found").waitForExistence(timeout: 10))

        // Act: open Song Tempo from the tempo's row
        app.buttons["Set Tempo…"].click()

        // Assert: nothing to choose or step yet, and nothing to use until
        // a tap
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertFalse(sheet.radioButtons.firstMatch.exists)
        XCTAssertFalse(sheet.buttons["Raise Tempo"].isEnabled)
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
    func testATempoPrintedOnATabIsTypedAndReturnUsesIt() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let field = sheet.openTempoField()

        // Act: type 96
        field.typeText("96")

        // Assert: chosen as it's typed
        XCTAssertTrue(sheet.buttons["Use 96 BPM"].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, 96 BPM, your own"].value as? Int, 1)

        // Act: use it: Return
        field.typeText("\r")

        // Assert
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.songTempo(reading: "96 BPM").waitForExistence(timeout: 5))
    }

    @MainActor
    func testATabsTempoIsTypedStraightOffTheKeyboard() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: 96, quickly, no field open
        app.typeText("96")

        // Assert: the field opens with both typed, none lost while it
        // takes the keyboard, and 96 is chosen as they're typed
        let field = sheet.textFields["Tempo chosen in beats a minute"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "96")
        let use = sheet.buttons["Use 96 BPM"]
        XCTAssertTrue(use.waitForExistence(timeout: 5))

        // Act: use it, by its button
        use.click()

        // Assert: 96 used
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.songTempo(reading: "96 BPM").waitForExistence(timeout: 5))
    }

    @MainActor
    func testATempoTypedOverTheDigitThatOpenedTheFieldReplacesIt() throws {
        // Arrange: 3 opened the tempo field, which now has the keyboard
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        app.typeKey("3", modifierFlags: [])
        let field = sheet.textFields["Tempo chosen in beats a minute"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let focused = expectation(
            for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)
        wait(for: [focused], timeout: 5)

        // Act: the 3 selected and typed over with 96
        app.typeKey("a", modifierFlags: .command)
        app.typeText("96")

        // Assert: 96 replaced the 3 rather than typing after it
        XCTAssertEqual(field.value as? String, "96")
    }

    @MainActor
    func testChoosingYourOwnTempoBeforeThereIsOneOpensTheField() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act
        sheet.chooseTempo("Your own: tap along, or type a tab's tempo below")

        // Assert: the field open to type in, the tempo found still chosen
        XCTAssertTrue(
            sheet.textFields["Tempo chosen in beats a minute"].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, \(Song120Tempo.found)"].value as? Int, 1)
    }

    @MainActor
    func testAConfirmedTempoHasDoneAloneAndEscapeCloses() throws {
        // Arrange: Half used, so the tempo is confirmed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        sheet.chooseTempo(Song120Tempo.half)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))

        // Act: open it again
        app.typeKey("b", modifierFlags: [.command, .option])

        // Assert: nothing to cancel
        XCTAssertTrue(sheet.buttons["Done"].waitForExistence(timeout: 10))
        XCTAssertFalse(sheet.buttons["Cancel"].exists)

        // Act: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: closed, the tempo kept
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.songTempo(reading: "60 BPM").exists)
    }

    @MainActor
    func testATypedTempoThatHalfGivesIsHalf() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act
        sheet.openTempoField().typeText("60")

        // Assert: Half chosen, and 60 isn't yours as well
        XCTAssertTrue(sheet.buttons["Use 60 BPM"].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, \(Song120Tempo.half)"].value as? Int, 1)
        XCTAssertFalse(sheet.radioButtons["Tempo, 60 BPM, your own"].exists)
    }

    @MainActor
    func testATempoNoSongHasIsRefusedSayingWhatToType() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let field = sheet.openTempoField()

        // Act: a tab that counts eighth notes
        field.typeText("300\r")

        // Assert: refused, saying what to type, the field still open
        let note = "Over 240 BPM: the tab likely counts eighth notes. Type half: 150."
        XCTAssertTrue(sheet.staticTexts[note].waitForExistence(timeout: 5), note)
        XCTAssertTrue(field.exists)
        XCTAssertFalse(sheet.buttons["Sounds Right"].isEnabled)

        // Act: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: only the field closed, the tempo found chosen again
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(sheet.exists)
        XCTAssertEqual(sheet.radioButtons["Tempo, \(Song120Tempo.found)"].value as? Int, 1)
    }

    @MainActor
    func testSpaceAndTTypeIntoTheTempoFieldNotPlayOrTap() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let field = sheet.openTempoField()

        // Act
        field.typeText(" t")

        // Assert: neither playing nor tapping
        XCTAssertTrue(sheet.buttons["Play"].exists)
        XCTAssertFalse(sheet.buttons["Pause"].exists)
        XCTAssertTrue(sheet.staticTexts["Press T each time your foot lands."].exists)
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
        XCTAssertEqual(sheet.radioButtons["Tempo, 121 BPM, your own"].value as? Int, 1)

        // Act: back a BPM
        sheet.buttons["Lower Tempo"].click()

        // Assert: the tempo found, chosen again, kept by Return
        XCTAssertTrue(sheet.buttons["Keep 120 BPM"].waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.radioButtons["Tempo, \(Song120Tempo.found)"].value as? Int, 1)
    }

    @MainActor
    func testAChoiceIsSteppedFromWhereItIs() throws {
        // Arrange: Half chosen
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.openSong120().click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        sheet.chooseTempo(Song120Tempo.half)
        XCTAssertTrue(sheet.buttons["Use 60 BPM"].waitForExistence(timeout: 5))

        // Act
        sheet.buttons["Raise Tempo"].click()

        // Assert: a BPM over half, not over the tempo found
        XCTAssertTrue(sheet.buttons["Use 61 BPM"].waitForExistence(timeout: 5))
    }
}
