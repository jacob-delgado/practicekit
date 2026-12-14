import XCTest

final class MetronomeUITests: UITestCase {
    @MainActor
    private func openMetronome() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.typeKey("m", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.windows["Metronome"].appears(within: 10))
        return app
    }

    @MainActor
    func testATempoCanBeTyped() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]
        let tempo = window.buttons["Tempo"]
        XCTAssertTrue(tempo.appears(within: 5))

        // Act: click the tempo, type 132, Return
        tempo.click()
        let field = window.textFields["Tempo in beats a minute"]
        XCTAssertTrue(field.appears(within: 5))
        field.typeKey("a", modifierFlags: .command)
        field.typeText("132\r")

        // Assert
        let set = window.buttons.matching(
            NSPredicate(format: "label == 'Tempo' AND value == '132 BPM'"))
        XCTAssertTrue(set.firstMatch.appears(within: 5))
    }

    @MainActor
    func testSpaceStartsAndStopsTheMetronome() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act: start
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(window.buttons["Stop the Click"].appears(within: 5))

        // Act: stop
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(window.buttons["Start the Click"].appears(within: 5))
    }

    @MainActor
    func testTwoAndFourOnlySilencesTheOtherBeats() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act
        window.radioButtons["2 and 4 Only"].click()

        // Assert
        XCTAssertTrue(window.buttons["Beat 1: silent"].exists)
        XCTAssertTrue(window.buttons["Beat 2: normal"].exists)
        XCTAssertEqual(window.radioButtons["2 and 4 Only"].value as? Int, 1)
    }

    @MainActor
    func testTwelveEightIsCountedInFourDottedQuarters() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act
        window.radioButtons["12/8"].click()

        // Assert: four beat lights, each three eighths
        XCTAssertTrue(window.buttons["Beat 4: normal"].appears(within: 5))
        XCTAssertFalse(window.buttons["Beat 5: normal"].exists)
        XCTAssertEqual(window.radioButtons["3 per beat"].value as? Int, 1)
    }

    @MainActor
    func testSevenEightAsTwoTwoThreeAccentsEachGroupAndBeatOneMost() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]
        window.radioButtons["7/8"].click()

        // Act
        window.radioButtons["2+2+3"].click()

        // Assert: beats 3 and 5 accented, 1 above them, the rest normal
        XCTAssertTrue(window.buttons["Beat 1: strong accent"].appears(within: 5))
        XCTAssertTrue(window.buttons["Beat 3: accent"].exists)
        XCTAssertTrue(window.buttons["Beat 5: accent"].exists)
        XCTAssertTrue(window.buttons["Beat 4: normal"].exists)
        XCTAssertTrue(window.buttons["Beat 7: normal"].exists)
        XCTAssertEqual(window.radioButtons["2+2+3"].value as? Int, 1)
        XCTAssertEqual(window.radioButtons["Accent on 1"].value as? Int, 0)
    }

    @MainActor
    func testGroupingsHaveARowOfTheirOwnOnlyInTheMetersThatHaveThem() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act: 7/8
        window.radioButtons["7/8"].click()

        // Assert: its groupings in a row apart from the emphasis presets
        let grouping = window.radioButtons["3+2+2"]
        XCTAssertTrue(grouping.appears(within: 5))
        let preset = window.radioButtons["Accent on 1"]
        XCTAssertGreaterThan(abs(grouping.frame.midY - preset.frame.midY), preset.frame.height)

        // Act: 4/4
        window.radioButtons["4/4"].click()

        // Assert: no groupings
        XCTAssertTrue(window.radioButtons["2 and 4 Only"].appears(within: 5))
        XCTAssertFalse(window.radioButtons["3+2+2"].exists)
    }

    @MainActor
    func testABeatSetByHandLeavesNoEmphasisChosen() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act: beat 3 from normal to silent
        window.buttons["Beat 3: normal"].click()

        // Assert: no segment chosen, and none that does nothing
        XCTAssertTrue(window.buttons["Beat 3: silent"].appears(within: 5))
        for preset in ["Accent on 1", "All Even", "2 and 4 Only"] {
            XCTAssertEqual(window.radioButtons[preset].value as? Int, 0, preset)
        }
        XCTAssertFalse(window.radioButtons["Custom"].exists)
    }

    @MainActor
    func testTheLightsSayTheyCanBeClicked() throws {
        // Act
        let app = openMetronome()

        // Assert
        let caption = "Click a light to change its beat: strong accent, accent, normal or silent."
        XCTAssertTrue(app.windows["Metronome"].staticTexts[caption].appears(within: 5))
    }

    @MainActor
    func testAnAccentedBeatsLightIsLargerNotOnlyAnotherColor() throws {
        // Act
        let app = openMetronome()

        // Assert
        let window = app.windows["Metronome"]
        let accent = window.buttons["Beat 1: accent"]
        XCTAssertTrue(accent.appears(within: 5))
        XCTAssertGreaterThan(accent.frame.width, window.buttons["Beat 2: normal"].frame.width)
    }

    @MainActor
    func testAStrongAccentsLightIsRingedLargerThanAnAccents() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]
        window.radioButtons["7/8"].click()

        // Act
        window.radioButtons["2+2+3"].click()

        // Assert
        let strong = window.buttons["Beat 1: strong accent"]
        XCTAssertTrue(strong.appears(within: 5))
        XCTAssertGreaterThan(strong.frame.width, window.buttons["Beat 3: accent"].frame.width)
    }

    @MainActor
    func testTheLightsOfAGroupingLeaveAGapBetweenGroups() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]
        window.radioButtons["7/8"].click()

        // Act
        window.radioButtons["2+2+3"].click()

        // Assert: wider from beat 2 to 3, across groups, than from 3 to 4
        let third = window.buttons["Beat 3: accent"]
        XCTAssertTrue(third.appears(within: 5))
        let across = third.frame.minX - window.buttons["Beat 2: normal"].frame.maxX
        let within = window.buttons["Beat 4: normal"].frame.minX - third.frame.maxX
        XCTAssertGreaterThan(across, within)
    }

    @MainActor
    func testClickingALightGoesThroughEveryLevel() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]
        XCTAssertTrue(window.buttons["Beat 2: normal"].appears(within: 5))

        // Act: click a normal beat
        window.buttons["Beat 2: normal"].click()

        // Assert: silent
        XCTAssertTrue(window.buttons["Beat 2: silent"].appears(within: 5))

        // Act: click it again
        window.buttons["Beat 2: silent"].click()

        // Assert: back to the loudest
        XCTAssertTrue(window.buttons["Beat 2: strong accent"].appears(within: 5))

        // Act: a third time
        window.buttons["Beat 2: strong accent"].click()

        // Assert: an accent
        XCTAssertTrue(window.buttons["Beat 2: accent"].appears(within: 5))

        // Act: a fourth time
        window.buttons["Beat 2: accent"].click()

        // Assert: round to where it began
        XCTAssertTrue(window.buttons["Beat 2: normal"].appears(within: 5))
    }

    @MainActor
    func testTheMetronomeCountsInOneBarUnlessChanged() throws {
        // Act
        let app = openMetronome()

        // Assert
        let oneBar = app.windows["Metronome"].radioButtons["1 bar"]
        XCTAssertTrue(oneBar.appears(within: 5))
        XCTAssertEqual(oneBar.value as? Int, 1)
    }

    @MainActor
    func testTheMetronomePassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openMetronome()

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testTapTempoNudgesAndBeatLightsSetTheRhythm() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act: tap four times about half a second apart, nudge up one, and
        // silence the first beat
        for _ in 0..<4 {
            window.buttons["Tap Tempo"].click()
            usleep(500_000)
        }
        let tapped =
            window.buttons["Tempo"].value as? String
        window.buttons["Faster"].click()
        window.buttons["Beat 1: accent"].click()
        window.buttons["Beat 1: normal"].click()

        // Assert
        XCTAssertNotEqual(tapped, "100 BPM", "tapping set a tempo")
        XCTAssertTrue(window.buttons["Beat 1: silent"].exists)
    }

    @MainActor
    func testTheSpeedTrainerStepsUpOnlyForACleanRun() throws {
        // Arrange: the trainer on, adding 5 BPM after each clean run, clicking
        let app = openMetronome()
        let window = app.windows["Metronome"]
        window.toggle(named: "Speed trainer: faster after clean runs").click()
        window.buttons["Start the Click"].click()
        let tempo = { window.buttons["Tempo"].value as? String }

        // Act: a miss
        app.typeKey(.delete, modifierFlags: [])

        // Assert: the tempo holds
        XCTAssertEqual(tempo(), "100 BPM")

        // Act: a clean run
        app.typeKey(.return, modifierFlags: [])

        // Assert: one step up
        let stepped = window.buttons.matching(
            NSPredicate(format: "label == 'Tempo' AND value == '105 BPM'"))
        XCTAssertTrue(stepped.firstMatch.appears(within: 5))
        window.buttons["Stop the Click"].click()
    }

    @MainActor
    func testTheSpokenCountCanBeChosenAndPlayed() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act
        window.radioButtons["Spoken"].click()
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(window.buttons["Stop the Click"].appears(within: 5))
        XCTAssertEqual(window.radioButtons["Spoken"].value as? Int, 1)
    }

    /// Beside a song's click the window shows the song's: it says where
    /// that click is set, dims the metronome's own settings, which the
    /// song's click doesn't play, and its − and + step the song's speed,
    /// never behind Song Tempo, which reads the song at the speed it was
    /// opened at.
    @MainActor
    func testBesideASongsClickOnlyItsSpeedChangesHereAndNotBehindSongTempo() throws {
        // Arrange: Song Long open, its beats found
        let app = FixtureLibrary(songs: ["Song Long"], screen: "1600x1000").launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].appears(within: 30))

        // Act: the window beside it
        app.typeKey("m", modifierFlags: [.command, .shift])

        // Assert: the window says where the song's click is set, and the
        // metronome's settings, which it doesn't play, are dimmed; the
        // song's speed can change here
        let window = app.windows["Metronome"]
        let set = "The song's click is set in the player"
        let line = window.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", set, set))
        XCTAssertTrue(line.firstMatch.appears(within: 5))
        XCTAssertFalse(window.radioButtons["4/4"].isEnabled, "Rhythm")
        XCTAssertFalse(window.radioButtons["Woodblock"].isEnabled, "Sound")
        let trainer = window.toggle(named: "Speed trainer: faster after clean runs")
        XCTAssertFalse(trainer.isEnabled, "Practice")
        let slower = window.buttons["Slower"]
        XCTAssertTrue(slower.appears(within: 5))
        XCTAssertTrue(slower.isEnabled)

        // Act: Song Tempo over the song
        app.windows["Song Long"].outlines["Songs"].staticTexts["Song Long"].click()
        app.typeKey("b", modifierFlags: [.command, .option])

        // Assert: its speed can't change here meanwhile
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 10))
        XCTAssertFalse(slower.isEnabled)
        XCTAssertFalse(window.buttons["Faster"].isEnabled)
    }
}
