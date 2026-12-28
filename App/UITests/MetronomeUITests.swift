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

    /// Also checks the tempo slider is named "Tempo" once: macOS joins a
    /// hidden label view and an accessibility label with the same words,
    /// which VoiceOver read twice and an exact query never found.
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
        XCTAssertTrue(window.sliders["Tempo"].exists, "the tempo slider is named Tempo, once")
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

    /// A new metronome counts in one bar. An odd meter's groupings, in a
    /// row of their own, accent each group, the bar's first beat ringed
    /// larger and a gap between groups; a meter without them offers the
    /// presets alone, which set every beat; and a compound meter's lights
    /// are its dotted quarters, beat 1 accented and three eighths clicked
    /// in each.
    ///
    /// The only check of what the window draws for a meter: its lights
    /// and the gaps between groups (`BeatLightRow`), and what its
    /// pickers show; MetronomeSettingsTests pins each meter's beats,
    /// groupings, accents and clicks.
    @MainActor
    func testMetersGroupingsAndPresetsSetTheBeatLightsAndClicks() throws {
        // Act: open the Metronome
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Assert: one bar counted in
        let oneBar = window.radioButtons["1 bar"]
        XCTAssertTrue(oneBar.appears(within: 5))
        XCTAssertEqual(oneBar.value as? Int, 1)

        // Act: 7/8
        window.radioButtons["7/8"].click()

        // Assert: its groupings in a row apart from the emphasis presets
        let grouping = window.radioButtons["3+2+2"]
        XCTAssertTrue(grouping.appears(within: 5))
        let preset = window.radioButtons["Accent on 1"]
        XCTAssertGreaterThan(abs(grouping.frame.midY - preset.frame.midY), preset.frame.height)

        // Act: grouped 2+2+3
        window.radioButtons["2+2+3"].click()

        // Assert: beats 3 and 5 accented, 1 above them, the rest normal
        let strong = window.buttons["Beat 1: strong accent"]
        XCTAssertTrue(strong.appears(within: 5))
        XCTAssertTrue(window.buttons["Beat 3: accent"].exists)
        XCTAssertTrue(window.buttons["Beat 5: accent"].exists)
        XCTAssertTrue(window.buttons["Beat 4: normal"].exists)
        XCTAssertTrue(window.buttons["Beat 7: normal"].exists)
        XCTAssertEqual(window.radioButtons["2+2+3"].value as? Int, 1)
        XCTAssertEqual(window.radioButtons["Accent on 1"].value as? Int, 0)

        // Assert: the strong accent's light ringed larger than an accent's,
        // and wider apart from beat 2 to 3, across groups, than from 3 to 4
        let third = window.buttons["Beat 3: accent"]
        XCTAssertGreaterThan(strong.frame.width, third.frame.width)
        let across = third.frame.minX - window.buttons["Beat 2: normal"].frame.maxX
        let within = window.buttons["Beat 4: normal"].frame.minX - third.frame.maxX
        XCTAssertGreaterThan(across, within)

        // Act: 4/4
        window.radioButtons["4/4"].click()

        // Assert: no groupings
        XCTAssertTrue(window.radioButtons["2 and 4 Only"].appears(within: 5))
        XCTAssertFalse(window.radioButtons["3+2+2"].exists)

        // Act: 2 and 4 only
        window.radioButtons["2 and 4 Only"].click()

        // Assert: the other beats silent
        XCTAssertTrue(window.buttons["Beat 1: silent"].appears(within: 5))
        XCTAssertTrue(window.buttons["Beat 2: normal"].exists)
        XCTAssertEqual(window.radioButtons["2 and 4 Only"].value as? Int, 1)

        // Act: 12/8
        window.radioButtons["12/8"].click()

        // Assert: four lights, a dotted quarter each, beat 1 accented as
        // a new meter's is, and three eighths clicked in each
        XCTAssertTrue(window.buttons["Beat 1: accent"].appears(within: 5))
        XCTAssertTrue(window.buttons["Beat 4: normal"].exists)
        let fifth = window.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Beat 5:'"))
        XCTAssertFalse(fifth.firstMatch.exists, "no fifth light")
        let threeEighths = window.radioButtons["3 per beat"]
        XCTAssertTrue(threeEighths.satisfies(within: 5) { $0.value as? Int == 1 })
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

    /// A metronome that couldn't reach the speakers as the app opened
    /// says why at the window's top, with Try Again in Start's place,
    /// which Return presses; it makes the player anew and starts the
    /// click, which Space stops. Under UI test the first player made
    /// is the hook's to refuse (`metronomeUnavailableAtFirst`); the
    /// model's own making of it is this test's to check, as the app
    /// target has no unit tests. Along the way the window passes the
    /// audit with the speed trainer on.
    @MainActor
    func testTryAgainBringsBackAClickThatCouldNotReachTheSpeakers() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.metronomeUnavailableAtFirst = true
        let app = library.launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10), "the app's window open")
        app.typeKey("m", modifierFlags: [.command, .shift])
        let window = app.windows["Metronome"]
        let problem = window.staticTexts[
            "The metronome could not reach your speakers or headphones. "
                + "Check Sound settings, then try again."]
        XCTAssertTrue(problem.appears(within: 10), "the window says the click can't be heard")
        XCTAssertLessThan(
            problem.frame.minY, window.buttons["Tap Tempo"].frame.minY, "why, at the top")
        XCTAssertFalse(window.buttons["Start the Click"].exists, "no Start that can't start")

        // Act: the speed trainer on
        app.toggle(named: "Speed trainer: faster after clean runs").click()

        // Assert: audited
        try app.auditAccessibility()

        // Act: Return
        app.typeKey(.return, modifierFlags: [])

        // Assert: nothing said, the click started, as ⌘K and the bar's
        // No Click Sound start it
        XCTAssertTrue(problem.disappears(within: 5), "Try Again made the click's player anew")
        XCTAssertFalse(window.buttons["Try Again"].exists, "nothing left to try again")
        XCTAssertTrue(window.buttons["Stop the Click"].appears(within: 5), "the click started")

        // Act: stop
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(window.buttons["Start the Click"].appears(within: 5), "the click stops")
    }

    @MainActor
    func testTheMetronomePassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openMetronome()

        // Act & Assert
        try app.auditAccessibility()
    }

    /// Tap Tempo sets a tempo, Faster nudges it, and a light clicked sets
    /// its beat by hand, which leaves no emphasis preset chosen and offers
    /// no Custom one.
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
        window.buttons["Click Faster"].click()
        window.buttons["Beat 1: accent"].click()
        window.buttons["Beat 1: normal"].click()

        // Assert: a tempo tapped, and a beat set by hand, which no
        // segment is chosen for, and none that does nothing is offered
        XCTAssertNotEqual(tapped, "100 BPM", "tapping set a tempo")
        XCTAssertTrue(window.buttons["Beat 1: silent"].appears(within: 5))
        for preset in ["Accent on 1", "All Even", "2 and 4 Only"] {
            XCTAssertEqual(window.radioButtons[preset].value as? Int, 0, preset)
        }
        XCTAssertFalse(window.radioButtons["Custom"].exists)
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
    ///
    /// The window decides what it dims (`MetronomeView`, `.disabled`),
    /// so this is the only check of it.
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
        let slower = window.buttons["Song Slower"]
        XCTAssertTrue(slower.appears(within: 5))
        XCTAssertTrue(slower.isEnabled)

        // Act: Song Tempo over the song
        app.windows["Song Long"].outlines["Songs"].staticTexts["Song Long"].click()
        app.typeKey("b", modifierFlags: [.command, .option])

        // Assert: its speed can't change here meanwhile
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 10))
        XCTAssertFalse(slower.isEnabled)
        XCTAssertFalse(window.buttons["Song Faster"].isEnabled)
    }
}
