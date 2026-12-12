import XCTest

/// The click in the bar on every screen (docs/design.md, *Bottom of every
/// screen*): practicing with a metronome is how slow and right becomes fast
/// and right, so it is never more than a key away.
final class ClickUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func bar(_ app: XCUIApplication) -> XCUIElement { app.groups["PlayerBar"] }

    /// The bar's tempo while the click is a song's own, saying `words`.
    @MainActor
    private func songsClick(_ app: XCUIApplication, saying words: String) -> XCUIElement {
        bar(app).buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@", words, words)
        ).firstMatch
    }

    /// A screen wide enough for the bar to show the click in full.
    private static let wide = "1600x1000"

    @MainActor
    func testTheClickIsInTheBarOnEveryScreen() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 10))

        // Act & Assert: Today, a song, Theory and Cards, the Journal
        for screen in ["Today", "Song A", "Theory and Cards", "Journal"] {
            sidebar.staticTexts[screen].click()
            XCTAssertTrue(
                bar(app).buttons["Start the Click"].waitForExistence(timeout: 10), "on \(screen)")
        }
        try app.auditAccessibility()
    }

    @MainActor
    func testCommandKStartsAndStopsTheClick() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(bar(app).buttons["Start the Click"].waitForExistence(timeout: 10))

        // Act
        app.typeKey("k", modifierFlags: .command)
        let started = bar(app).buttons["Stop the Click"].waitForExistence(timeout: 5)
        app.typeKey("k", modifierFlags: .command)

        // Assert
        XCTAssertTrue(started)
        XCTAssertTrue(bar(app).buttons["Start the Click"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testFasterSlowerAndTheMetronomeWindow() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], screen: Self.wide).launch()
        XCTAssertTrue(bar(app).buttons["Click off: 100 BPM"].waitForExistence(timeout: 10))

        // Act: faster twice, slower once, then the tempo opens the window
        bar(app).buttons["Click Faster"].click()
        bar(app).buttons["Click Faster"].click()
        bar(app).buttons["Click Slower"].click()
        let tempo = bar(app).buttons["Click off: 105 BPM"].waitForExistence(timeout: 5)
        bar(app).buttons["Click off: 105 BPM"].click()

        // Assert
        XCTAssertTrue(tempo)
        XCTAssertTrue(app.windows["Metronome"].waitForExistence(timeout: 5))
    }

    /// Every command has a menu item: the click's tempo too, for a
    /// person who can't reach the bar's small buttons.
    @MainActor
    func testThePlaybackMenuMovesAndTapsTheClicksTempo() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], screen: Self.wide).launch()
        XCTAssertTrue(bar(app).buttons["Click off: 100 BPM"].waitForExistence(timeout: 10))

        // Act: faster twice, slower once
        for item in ["Click Faster", "Click Faster", "Click Slower"] {
            app.menuBars.menuBarItems["Playback"].click()
            app.menuItems[item].click()
        }

        // Assert: the tempo moved, and Tap Tempo is there to set one
        XCTAssertTrue(bar(app).buttons["Click off: 105 BPM"].waitForExistence(timeout: 5))
        app.menuBars.menuBarItems["Playback"].click()
        XCTAssertTrue(app.menuItems["Tap Tempo"].isEnabled)
        app.typeKey(.escape, modifierFlags: [])
    }

    /// Its beats not found, a song still has a tempo to click at.
    @MainActor
    func testASongWithoutBeatsStartsTheClickAtItsTempo() throws {
        // Arrange: a 90 BPM song with silent drums
        let app = FixtureLibrary(songs: ["Song Beatless 90"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Beatless 90"].click()
        let noBeats = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
            "The drums have no steady beat", "The drums have no steady beat")
        XCTAssertTrue(
            app.staticTexts.matching(noBeats).firstMatch.waitForExistence(timeout: 30),
            "the search for beats ended without any")

        // Act
        app.typeKey("k", modifierFlags: .command)

        // Assert
        let tempo = bar(app).buttons.matching(NSPredicate(format: "label CONTAINS '90 BPM'"))
        XCTAssertTrue(tempo.firstMatch.waitForExistence(timeout: 5))
        app.typeKey("k", modifierFlags: .command)
    }

    @MainActor
    func testAScaleStepStartsTheClickAtItsTempo() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], screen: Self.wide).launch()

        // Act: a session of only the scale
        app.startSession(song: nil, drills: ["Scale"])
        let clicking = bar(app).buttons["Stop the Click"].waitForExistence(timeout: 5)
        let atEighty = bar(app).buttons["Click: 80 BPM"].exists
        bar(app).buttons["Stop the Click"].click()

        // Assert: started at the gate's tempo; turned off, the bar says so
        XCTAssertTrue(clicking)
        XCTAssertTrue(atEighty)
        let start = bar(app).buttons["Start the Click"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(start.value as? String, "Click off: this step plays at 80 BPM")
        XCTAssertTrue(bar(app).buttons["Click off: 80 BPM"].exists)
    }

    @MainActor
    func testAStepAtTheTempoOfTheOneBeforeStartsItsClick() throws {
        // Arrange: ten minutes on Song 120, on to its reps, its tracks
        // deleted there and played with the click, at 120; the click
        // stopped
        let app = FixtureLibrary(songs: ["Song 120"], screen: Self.wide).launch()
        app.startSession("10 min", song: "Song 120")
        for _ in 0..<3 where !app.buttons["Clean"].waitForExistence(timeout: 3) {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        app.deleteTracksInSettings(of: "Song 120")
        XCTAssertTrue(app.buttons["Play It with the Click"].waitForExistence(timeout: 10))
        app.buttons["Play It with the Click"].click()
        XCTAssertTrue(bar(app).buttons["Click: 120 BPM"].waitForExistence(timeout: 5))
        bar(app).buttons["Stop the Click"].click()
        XCTAssertTrue(bar(app).buttons["Start the Click"].waitForExistence(timeout: 5))

        // Act: on to Eyes Closed, on the song played with the click too
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert: its click starts, as every step's with a tempo does
        XCTAssertTrue(bar(app).buttons["Stop the Click"].waitForExistence(timeout: 5))
        XCTAssertTrue(bar(app).buttons["Click: 120 BPM"].exists)
    }

    @MainActor
    func testWhileTheSongPlaysTheClickFollowsItsBeats() throws {
        // Arrange: the metronome clicking, then a song with found beats
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        XCTAssertTrue(bar(app).buttons["Start the Click"].waitForExistence(timeout: 10))
        bar(app).buttons["Start the Click"].click()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let songClick = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(songClick.waitForExistence(timeout: 30))

        // Act: play, so the song's beats take over; then pause
        app.typeKey(" ", modifierFlags: [])
        let following = songsClick(app, saying: "following the band").waitForExistence(timeout: 10)
        app.typeKey(" ", modifierFlags: [])

        // Assert: one click, the song's, which comes in again as it plays:
        // paused, nothing is heard, and the button says so
        XCTAssertTrue(following)
        XCTAssertEqual(songClick.value as? Int, 1)
        XCTAssertTrue(bar(app).buttons["Start the Click"].waitForExistence(timeout: 5))
        let waiting = songsClick(app, saying: "Click at Play: about")
        XCTAssertTrue(waiting.exists)
        XCTAssertEqual(
            bar(app).buttons["Start the Click"].value as? String, "Off until Play")
    }

    @MainActor
    func testAPausedSongWithBeatsShowsItsClickNotTheMetronomes() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()

        // Act: the song open, its beats found, not playing
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].waitForExistence(
                timeout: 30))

        // Assert: one tempo on the bar, the song's, which its speed sets
        let songs = songsClick(app, saying: "Click off: about")
        XCTAssertTrue(songs.waitForExistence(timeout: 5))
        XCTAssertFalse(bar(app).buttons["Click off: 100 BPM"].exists)
        XCTAssertFalse(bar(app).buttons["Click Faster"].exists)
        XCTAssertFalse(bar(app).buttons["Tap Tempo"].isEnabled)
    }

    @MainActor
    func testCommandKOnAPausedSongPlaysItsOwnClickOnThroughPlay() throws {
        // Arrange: the song open, its beats found, its own click off
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let songClick = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(songClick.waitForExistence(timeout: 30))

        // Act: ⌘K while paused
        app.typeKey("k", modifierFlags: .command)

        // Assert: heard at once, the song's own click on its beats, never
        // the metronome's
        XCTAssertTrue(bar(app).buttons["Stop the Click"].waitForExistence(timeout: 5))
        XCTAssertEqual(songClick.value as? Int, 1)
        XCTAssertFalse(bar(app).buttons["Click: 100 BPM"].exists)

        // Act: play
        app.typeKey(" ", modifierFlags: [])

        // Assert: the song's own carries on
        let following = songsClick(app, saying: "following the band").waitForExistence(timeout: 10)
        XCTAssertTrue(following)
        XCTAssertTrue(bar(app).buttons["Stop the Click"].exists)
    }

    /// ⌘K with the Metronome window in front answers for the song beside
    /// the click, as the bar does: never a second click.
    @MainActor
    func testCommandKInTheMetronomeWindowStopsTheSongsClick() throws {
        // Arrange: a song with found beats playing, its own click on, and
        // the Metronome window in front
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let songClick = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(songClick.waitForExistence(timeout: 30))
        songClick.click()
        app.typeKey(" ", modifierFlags: [])
        app.typeKey("m", modifierFlags: [.command, .shift])
        let window = app.windows["Metronome"]
        XCTAssertTrue(window.buttons["Stop the Click"].waitForExistence(timeout: 5))

        // Act
        app.typeKey("k", modifierFlags: .command)

        // Assert: the song's click off, and no metronome started
        XCTAssertTrue(window.buttons["Start the Click"].waitForExistence(timeout: 5))
        XCTAssertEqual(songClick.value as? Int, 0)
    }

    /// Two clicks never play at once: the Metronome window's Start, while
    /// a song plays on its beats, turns the song's own click on.
    @MainActor
    func testTheMetronomeWindowsStartOverASongPlayingIsTheSongsClick() throws {
        // Arrange: the Metronome window open, then a song with found beats
        // playing, its own click off
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        XCTAssertTrue(bar(app).buttons["Click off: 100 BPM"].waitForExistence(timeout: 10))
        bar(app).buttons["Click off: 100 BPM"].click()
        let window = app.windows["Metronome"]
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let songClick = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(songClick.waitForExistence(timeout: 30))
        app.typeKey(" ", modifierFlags: [])
        let songs = window.staticTexts["− and + change the song's speed."]
        XCTAssertTrue(songs.waitForExistence(timeout: 10), "the window shows the song's click")
        // In front again, over the main window the song was chosen in.
        app.typeKey("m", modifierFlags: [.command, .shift])

        // Act
        window.buttons["Start the Click"].click()

        // Assert: the song's own click on, and the window says so
        XCTAssertTrue(window.buttons["Stop the Click"].waitForExistence(timeout: 5))
        XCTAssertEqual(songClick.value as? Int, 1)
    }

    @MainActor
    func testBesideASongsClickTheMetronomesOwnSettingsAreDimmed() throws {
        // Arrange: a song with found beats open
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].waitForExistence(timeout: 30))

        // Act
        app.typeKey("m", modifierFlags: [.command, .shift])

        // Assert: the window says where the song's click is set, and the
        // metronome's settings, which it doesn't play, are dimmed
        let window = app.windows["Metronome"]
        let set = "The song's click is set in the player"
        let line = window.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", set, set))
        XCTAssertTrue(line.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(window.radioButtons["4/4"].isEnabled, "Rhythm")
        XCTAssertFalse(window.radioButtons["Woodblock"].isEnabled, "Sound")
        let name = "Speed trainer: faster after clean runs"
        let toggle = window.switches[name]
        let trainer = toggle.waitForExistence(timeout: 2) ? toggle : window.checkBoxes[name]
        XCTAssertFalse(trainer.isEnabled, "Practice")
    }

    /// Two clicks are never heard at once: a step's click gives way to the
    /// song's own while a song with found beats plays, and comes back at
    /// pause.
    @MainActor
    func testAStepsClickGivesWayWhileASongPlaysAndComesBackAtPause() throws {
        // Arrange: the scale step clicking at 80, then a song with found
        // beats open, its own click off
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        app.startSession(song: nil, drills: ["Scale"])
        XCTAssertTrue(bar(app).buttons["Click: 80 BPM"].waitForExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].waitForExistence(timeout: 30))
        XCTAssertTrue(bar(app).buttons["Stop the Click"].exists)

        // Act: play
        app.typeKey(" ", modifierFlags: [])

        // Assert: playing: the song's click, off, shown; the step's silent
        // until pause, so the button says nothing is heard
        let songs = songsClick(app, saying: "Step's click at pause: 80 BPM")
        XCTAssertTrue(songs.waitForExistence(timeout: 10))
        XCTAssertTrue(bar(app).buttons["Start the Click"].exists)
        XCTAssertFalse(bar(app).buttons["Click: 80 BPM"].exists)

        // Act: pause
        app.typeKey(" ", modifierFlags: [])

        // Assert: paused: the step's click back
        XCTAssertTrue(bar(app).buttons["Click: 80 BPM"].waitForExistence(timeout: 5))
        XCTAssertTrue(bar(app).buttons["Stop the Click"].exists)
    }

    @MainActor
    func testStoppingTheClickOverAPausedSongStopsEveryClick() throws {
        // Arrange: the song's own click on, the song paused, and the
        // click started from the Metronome window: the song's, played on
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let songClick = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(songClick.waitForExistence(timeout: 30))
        songClick.click()
        app.typeKey("m", modifierFlags: [.command, .shift])
        app.windows["Metronome"].buttons["Start the Click"].click()
        let stop = bar(app).buttons["Stop the Click"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))

        // Act
        stop.click()

        // Assert: one press, and no click is left on
        XCTAssertTrue(bar(app).buttons["Start the Click"].waitForExistence(timeout: 5))
        XCTAssertEqual(songClick.value as? Int, 0)
    }

    @MainActor
    func testInTheSmallestWindowTheClickShrinksButStillStartsAndStops() throws {
        // Arrange: a step that starts the click, in the smallest window
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()
        app.startSession(song: nil, drills: ["Scale"])
        let stop = bar(app).buttons["Stop the Click"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))

        // Act
        stop.click()

        // Assert: off, and the button says the step's tempo
        let start = bar(app).buttons["Start the Click"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(start.value as? String, "Click off: this step plays at 80 BPM")
        XCTAssertTrue(
            bar(app).buttons["Finish and Save"].exists || bar(app).buttons["Finish"].exists)
    }
}
