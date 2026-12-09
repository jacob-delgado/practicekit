import XCTest

final class MetronomeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openMetronome() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.typeKey("m", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.windows["Metronome"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func testATempoCanBeTyped() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]
        let tempo = window.buttons["Tempo"]
        XCTAssertTrue(tempo.waitForExistence(timeout: 5))

        // Act: click the tempo, type 132, Return
        tempo.click()
        let field = window.textFields["Tempo in beats a minute"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeKey("a", modifierFlags: .command)
        field.typeText("132\r")

        // Assert
        let set = window.buttons.matching(
            NSPredicate(format: "label == 'Tempo' AND value == '132 BPM'"))
        XCTAssertTrue(set.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testSpaceStartsAndStopsTheMetronome() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act: start
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(window.buttons["Stop"].waitForExistence(timeout: 5))

        // Act: stop
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(window.buttons["Start"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(window.buttons["Beat 4: normal"].waitForExistence(timeout: 5))
        XCTAssertFalse(window.buttons["Beat 5: normal"].exists)
        XCTAssertEqual(window.radioButtons["3 per beat"].value as? Int, 1)
    }

    @MainActor
    func testSevenEightAsTwoTwoThreeAccentsTheStartOfEachGroup() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]
        window.radioButtons["7/8"].click()

        // Act
        window.radioButtons["2+2+3"].click()

        // Assert: beats 1, 3 and 5 accented, the rest normal
        XCTAssertTrue(window.buttons["Beat 3: accent"].waitForExistence(timeout: 5))
        XCTAssertTrue(window.buttons["Beat 5: accent"].exists)
        XCTAssertTrue(window.buttons["Beat 4: normal"].exists)
        XCTAssertTrue(window.buttons["Beat 7: normal"].exists)
        XCTAssertEqual(window.radioButtons["2+2+3"].value as? Int, 1)
    }

    @MainActor
    func testABeatSetByHandShowsTheEmphasisAsCustom() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act: beat 3 from normal to silent
        window.buttons["Beat 3: normal"].click()

        // Assert
        XCTAssertEqual(window.radioButtons["Custom"].value as? Int, 1)
        XCTAssertEqual(window.radioButtons["Accent on 1"].value as? Int, 0)
    }

    @MainActor
    func testAnAccentedBeatsLightIsLargerNotOnlyAnotherColor() throws {
        // Act
        let app = openMetronome()

        // Assert
        let window = app.windows["Metronome"]
        let accent = window.buttons["Beat 1: accent"]
        XCTAssertTrue(accent.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(accent.frame.width, window.buttons["Beat 2: normal"].frame.width)
    }

    @MainActor
    func testTheMetronomeCountsInOneBarUnlessChanged() throws {
        // Act
        let app = openMetronome()

        // Assert
        let oneBar = app.windows["Metronome"].radioButtons["1 bar"]
        XCTAssertTrue(oneBar.waitForExistence(timeout: 5))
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
        let name = "Speed trainer: faster after clean runs"
        let toggle = window.switches[name]
        (toggle.waitForExistence(timeout: 2) ? toggle : window.checkBoxes[name]).click()
        window.buttons["Start"].click()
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
        XCTAssertTrue(stepped.firstMatch.waitForExistence(timeout: 5))
        window.buttons["Stop"].click()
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
        XCTAssertTrue(window.buttons["Stop"].waitForExistence(timeout: 5))
        XCTAssertEqual(window.radioButtons["Spoken"].value as? Int, 1)
    }
}
