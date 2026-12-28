import XCTest

/// The click in the bar on every screen (docs/design.md, *Bottom of every
/// screen*): practicing with a metronome is how slow and right becomes fast
/// and right, so it is never more than a key away.
final class ClickUITests: UITestCase {
    @MainActor
    private func bar(_ app: XCUIApplication) -> XCUIElement { app.groups["PlayerBar"] }

    /// The bar's click saying `words`: its tempo, or where the bar has no
    /// room for that, its button, which says the tempo in its place.
    @MainActor
    private func click(_ app: XCUIApplication, saying words: String) -> XCUIElement {
        bar(app).buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@", words, words)
        ).firstMatch
    }

    /// On every screen, in a group VoiceOver names Click, never the
    /// Metronome: it holds a song's own click and its speed too.
    @MainActor
    func testTheClickIsInTheBarOnEveryScreen() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.appears(within: 10))

        // Act & Assert: Today, a song, Theory and Cards, the Journal
        for screen in ["Today", "Song A", "Theory and Cards", "Journal"] {
            sidebar.staticTexts[screen].click()
            XCTAssertTrue(
                bar(app).groups["Click"].buttons["Start the Click"].appears(within: 10),
                "the Click group's button on \(screen)")
        }
        try app.auditAccessibility()
    }

    /// ⌘K starts the click and stops it. The tempo is as wide as its
    /// longest wording, "Click off: 100 BPM", so the bar's controls keep
    /// their places as the click starts. With no song open, the display
    /// shows the click's tempo while it clicks, said as the click's, and
    /// none while it doesn't.
    @MainActor
    func testCommandKStartsAndStopsTheClick() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], screen: FixtureLibrary.screenAsWideAsCIs)
            .launch()
        let off = bar(app).buttons["Click off: 100 BPM"]
        XCTAssertTrue(off.appears(within: 10))
        let widthOff = off.frame.width
        XCTAssertTrue(display(app, matching: Self.noTempo).exists, "no tempo while nothing clicks")

        // Act: started
        app.typeKey("k", modifierFlags: .command)

        // Assert: started, the tempo as wide as it was, and in the display
        let on = bar(app).buttons["Click: 100 BPM"]
        XCTAssertTrue(bar(app).buttons["Stop the Click"].appears(within: 5))
        XCTAssertTrue(on.appears(within: 5))
        XCTAssertEqual(on.frame.width, widthOff, accuracy: 0.5)
        XCTAssertTrue(
            display(app, matching: "(?s).*Click at 100 BPM.*").appears(within: 5),
            "the display shows the click's tempo, said as the click's")

        // Act: stopped
        app.typeKey("k", modifierFlags: .command)

        // Assert: stopped, no tempo in the display
        XCTAssertTrue(bar(app).buttons["Start the Click"].appears(within: 5))
        XCTAssertTrue(
            display(app, matching: Self.noTempo).appears(within: 5), "no tempo once it stops")
    }

    /// The display's tempo figure with none to show: "–" over "BPM".
    private static let noTempo = "(?s)Nothing playing.*–,? BPM.*"

    /// The bar's element, the display among them, whose words match
    /// `pattern`.
    @MainActor
    private func display(_ app: XCUIApplication, matching pattern: String) -> XCUIElement {
        bar(app).descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", pattern, pattern)
        ).firstMatch
    }

    /// The flow test of the bar's Faster and Slower: other tests start
    /// with the click at their tempo (`FixtureLibrary.clickBPM`), set as
    /// the Metronome window's slider and Tap Tempo set it. From two digits
    /// to three, the tempo keeps its width, so the bar doesn't shift.
    @MainActor
    func testFasterSlowerAndTheMetronomeWindow() throws {
        // Arrange
        let app = FixtureLibrary(
            songs: ["Song A"], screen: FixtureLibrary.screenAsWideAsCIs, clickBPM: 95
        ).launch()
        let twoDigits = bar(app).buttons["Click off: 95 BPM"]
        XCTAssertTrue(twoDigits.appears(within: 10))
        let widthAt95 = twoDigits.frame.width

        // Act: faster twice, slower once, then the tempo opens the window
        bar(app).buttons["Click Faster"].click()
        bar(app).buttons["Click Faster"].click()
        bar(app).buttons["Click Slower"].click()
        let threeDigits = bar(app).buttons["Click off: 100 BPM"]
        let moved = threeDigits.appears(within: 5)
        let widthAt100 = threeDigits.frame.width
        threeDigits.click()

        // Assert
        XCTAssertTrue(moved)
        XCTAssertEqual(widthAt100, widthAt95, accuracy: 0.5, "the tempo as wide at 100 as at 95")
        XCTAssertTrue(app.windows["Metronome"].appears(within: 5))
    }

    /// The bar's − and + for the metronome are a stepped number's, as
    /// every one in the app is (`PlusMinus`): at the fastest tempo the
    /// person sets, + is dimmed, and so is the Playback menu's Click
    /// Faster.
    @MainActor
    func testAtTheFastestTempoClickFasterIsDisabled() throws {
        // Arrange
        let app = FixtureLibrary(
            songs: ["Song A"], screen: FixtureLibrary.screenAsWideAsCIs, clickBPM: 240
        ).launch()
        XCTAssertTrue(bar(app).buttons["Click off: 240 BPM"].appears(within: 10))

        // Act & Assert: the bar
        XCTAssertFalse(bar(app).buttons["Click Faster"].isEnabled, "Click Faster at 240 BPM")
        XCTAssertTrue(bar(app).buttons["Click Slower"].isEnabled, "Click Slower at 240 BPM")

        // Act: the Playback menu
        app.menuBars.menuBarItems["Playback"].click()

        // Assert: as the bar
        XCTAssertFalse(app.menuItems["Click Faster"].isEnabled, "Playback › Click Faster at 240")
        XCTAssertTrue(app.menuItems["Click Slower"].isEnabled, "Playback › Click Slower at 240")
        app.typeKey(.escape, modifierFlags: [])
    }

    /// Every command has a menu item: the click's tempo too, for a
    /// person who can't reach the bar's small buttons.
    @MainActor
    func testThePlaybackMenuMovesAndTapsTheClicksTempo() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], screen: FixtureLibrary.screenAsWideAsCIs)
            .launch()
        XCTAssertTrue(bar(app).buttons["Click off: 100 BPM"].appears(within: 10))

        // Act: faster twice, slower once
        for item in ["Click Faster", "Click Faster", "Click Slower"] {
            app.menuBars.menuBarItems["Playback"].click()
            app.menuItems[item].click()
        }

        // Assert: the tempo moved, and Tap Tempo is there to set one
        XCTAssertTrue(bar(app).buttons["Click off: 105 BPM"].appears(within: 5))
        app.menuBars.menuBarItems["Playback"].click()
        XCTAssertTrue(app.menuItems["Tap Tempo"].isEnabled)
        app.typeKey(.escape, modifierFlags: [])
    }

    /// Its beats not found, a song still has a tempo to click at, which
    /// follows the song's speed, and its tempo corrected in Song Tempo,
    /// and undone. The only check that the speed's and the tempo's
    /// changes tell the metronome; the rule it follows is
    /// `TempoFromSongTests`'.
    @MainActor
    func testASongWithoutBeatsStartsTheClickAtItsTempo() throws {
        // Arrange: a 90 BPM song with silent drums
        let app = FixtureLibrary(
            songs: ["Song Beatless 90"], screen: FixtureLibrary.screenAsWideAsCIs
        ).launch()
        app.outlines["Songs"].staticTexts["Song Beatless 90"].click()
        let noBeats = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
            "The drums have no steady beat", "The drums have no steady beat")
        XCTAssertTrue(
            app.staticTexts.matching(noBeats).firstMatch.appears(within: 30),
            "the search for beats ended without any")

        // Act: the click
        app.typeKey("k", modifierFlags: .command)

        // Assert: at the song's tempo
        XCTAssertTrue(
            bar(app).buttons["Click: 90 BPM"].appears(within: 5), "the click at the song's 90 BPM")

        // Act: the song slower, a step of 5% of 90
        app.typeKey("-", modifierFlags: [])

        // Assert: the click slows with it
        XCTAssertTrue(
            bar(app).buttons["Click: 85 BPM"].appears(within: 5), "the click at the slowed 85 BPM")

        // Act: back to full speed, then the tempo halved in Song Tempo
        app.typeKey("=", modifierFlags: [])
        XCTAssertTrue(bar(app).buttons["Click: 90 BPM"].appears(within: 5), "at full speed")
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))
        sheet.chooseTempo(
            "45 BPM, half: if your foot lands on every other beat at 90, as in a ballad with busy "
                + "hi-hats")
        sheet.buttons["Use 45 BPM"].click()

        // Assert: the click at the tempo corrected
        XCTAssertTrue(
            bar(app).buttons["Click: 45 BPM"].appears(within: 5), "the click at the halved 45 BPM")

        // Act: Edit › Undo
        app.menuBars.menuBarItems["Edit"].click()
        app.menuItems["undo:"].click()

        // Assert: the click at the tempo put back
        XCTAssertTrue(
            bar(app).buttons["Click: 90 BPM"].appears(within: 5), "the click at 90 BPM again")
        app.typeKey("k", modifierFlags: .command)
    }

    @MainActor
    func testAScaleStepStartsTheClickAtItsTempo() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], screen: FixtureLibrary.screenAsWideAsCIs)
            .launch()

        // Act: a session of only the scale
        app.startSession(song: nil, drills: ["Scale"])
        let clicking = bar(app).buttons["Stop the Click"].appears(within: 5)
        let atEighty = click(app, saying: "Click: 80 BPM").exists
        bar(app).buttons["Stop the Click"].click()

        // Assert: started at the gate's tempo; turned off, the bar says so
        XCTAssertTrue(clicking, "the step starts the click")
        XCTAssertTrue(atEighty, "at the gate's 80 BPM")
        let start = bar(app).buttons["Start the Click"]
        XCTAssertTrue(start.appears(within: 5), "stopped")
        XCTAssertEqual(
            start.value as? String, "Click off: this step plays at 80 BPM",
            "the button says the step's tempo")
        XCTAssertTrue(
            bar(app).buttons["Click off: 80 BPM"].exists, "the step's tempo, kept in the bar")
    }

    @MainActor
    func testAStepAtTheTempoOfTheOneBeforeStartsItsClick() throws {
        // Arrange: ten minutes on Song 120, on to its reps, its tracks
        // deleted there and played with the click, at 120; the click
        // stopped
        let app = FixtureLibrary(songs: ["Song 120"], screen: FixtureLibrary.screenAsWideAsCIs)
            .launch()
        app.startSession("10 min", song: "Song 120")
        for _ in 0..<3 where !app.buttons["Clean"].appears(within: 3) {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        app.deleteTracksInSettings(of: "Song 120")
        XCTAssertTrue(app.buttons["Play It with the Click"].appears(within: 10))
        app.buttons["Play It with the Click"].click()
        XCTAssertTrue(
            click(app, saying: "Click: 120 BPM").appears(within: 5), "the click at the song's 120")
        bar(app).buttons["Stop the Click"].click()
        XCTAssertTrue(bar(app).buttons["Start the Click"].appears(within: 5), "the click stopped")

        // Act: on to Eyes Closed, on the song played with the click too
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert: its click starts, as every step's with a tempo does,
        // whatever room the bar leaves its tempo
        XCTAssertTrue(
            bar(app).buttons["Stop the Click"].appears(within: 5), "Eyes Closed starts its click")
        XCTAssertTrue(click(app, saying: "Click: 120 BPM").exists, "at the song's 120 BPM")
    }

    /// A song's beats take the click over from the metronome as it plays,
    /// and paused, its click waits for Play; with its own click off, the
    /// bar shows the song's tempo and none of the metronome's controls;
    /// and ⌘K over the paused song plays its own click on, which Play
    /// hands to the song's own.
    ///
    /// The only check of three app calls into the click's hand-off.
    /// Play tells the metronome the song plays on its beats
    /// (`PlayerModel.onPlaysOnItsBeats`, set in `MetronomeModel.open`):
    /// without that call the metronome keeps clicking, which is why it
    /// starts first here;
    /// ClickHandOffSequenceTests.playBesideTheMetronomeHandsOverInPlaysOwnCall
    /// pins the rule. The bar reads a paused song's click as the song's
    /// (`ClickControls.songWhoseClickShows`;
    /// ClickHandOffTests.aPausedSongShowsItsClick). And Play hands a
    /// click played on to the song's own (`songClick.songPlays()` in
    /// `PlayerModel.startPlaying`;
    /// SongClickStateTests.playThenPauseTheHandOverIsDone).
    @MainActor
    func testTheClickFollowsASongsBeatsPlayingAndPaused() throws {
        // Arrange: the metronome clicking, then a song with found beats
        let app = FixtureLibrary(songs: ["Song Long"], screen: FixtureLibrary.screenAsWideAsCIs)
            .launch()
        XCTAssertTrue(bar(app).buttons["Start the Click"].appears(within: 10))
        bar(app).buttons["Start the Click"].click()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let songClick = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(songClick.appears(within: 30))

        // Act: play, so the song's beats take over; then pause
        app.typeKey(" ", modifierFlags: [])
        let following = click(app, saying: "following the band").appears(within: 10)
        app.typeKey(" ", modifierFlags: [])

        // Assert: one click, the song's, which comes in again as it plays:
        // paused, nothing is heard, and the button says so
        XCTAssertTrue(following)
        XCTAssertEqual(songClick.value as? Int, 1)
        XCTAssertTrue(bar(app).buttons["Start the Click"].appears(within: 5))
        let waiting = click(app, saying: "Click at Play: about")
        XCTAssertTrue(waiting.exists)
        XCTAssertEqual(
            bar(app).buttons["Start the Click"].value as? String, "Off until Play")

        // Act: the song's own click off, still paused
        songClick.click()

        // Assert: one tempo on the bar still, the song's, which its speed
        // sets: none of the metronome's to change
        let songs = click(app, saying: "Click off: about")
        XCTAssertTrue(songs.appears(within: 5))
        XCTAssertFalse(bar(app).buttons["Click off: 100 BPM"].exists)
        XCTAssertFalse(bar(app).buttons["Click Faster"].exists)
        XCTAssertFalse(bar(app).buttons["Tap Tempo"].isEnabled)

        // Act: ⌘K, still paused
        app.typeKey("k", modifierFlags: .command)

        // Assert: heard at once, the song's own click played on
        XCTAssertTrue(bar(app).buttons["Stop the Click"].appears(within: 5))
        XCTAssertEqual(songClick.value as? Int, 1)

        // Act: play
        app.typeKey(" ", modifierFlags: [])

        // Assert: playing
        XCTAssertTrue(app.buttons["Pause"].appears(within: 10))

        // Act: pause
        app.typeKey(" ", modifierFlags: [])

        // Assert: Play handed it to the song's own, which waits for Play
        // again: paused, nothing is heard
        let start = bar(app).buttons["Start the Click"]
        XCTAssertTrue(start.appears(within: 5))
        XCTAssertEqual(start.value as? String, "Off until Play")
    }

    /// Two clicks never play at once: the Metronome window's Start, while
    /// a song plays on its beats, turns the song's own click on.
    @MainActor
    func testTheMetronomeWindowsStartOverASongPlayingIsTheSongsClick() throws {
        // Arrange: the Metronome window open, then a song with found beats
        // playing, its own click off
        let app = FixtureLibrary(songs: ["Song Long"], screen: FixtureLibrary.screenAsWideAsCIs)
            .launch()
        XCTAssertTrue(bar(app).buttons["Click off: 100 BPM"].appears(within: 10))
        bar(app).buttons["Click off: 100 BPM"].click()
        let window = app.windows["Metronome"]
        XCTAssertTrue(window.appears(within: 5))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let songClick = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(songClick.appears(within: 30))
        app.typeKey(" ", modifierFlags: [])
        let songs = window.staticTexts["− and + change the song's speed."]
        XCTAssertTrue(songs.appears(within: 10), "the window shows the song's click")
        // In front again, over the main window the song was chosen in.
        app.typeKey("m", modifierFlags: [.command, .shift])

        // Act
        window.buttons["Start the Click"].click()

        // Assert: the song's own click on, and the window says so
        XCTAssertTrue(window.buttons["Stop the Click"].appears(within: 5))
        XCTAssertEqual(songClick.value as? Int, 1)
    }

    /// A click that couldn't reach the speakers as the app opened says so
    /// in the bar, behind the warning sign, and opens the Metronome window,
    /// whose Try Again brings it back. Under UI test the first player made
    /// is the hook's to refuse (`metronomeUnavailableAtFirst`); the bar's
    /// reading of the metronome's problem (`Click.whyUnheard`) is this
    /// test's to check, as the app target has no unit tests.
    @MainActor
    func testTheBarsClickThatCantPlaySaysSoAndOpensTheMetronome() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.metronomeUnavailableAtFirst = true
        let app = library.launch()
        let unheard = bar(app).buttons["Click Can't Play"]
        XCTAssertTrue(unheard.appears(within: 10), "the bar says the click can't play")

        // Act
        unheard.click()

        // Assert: the Metronome window, saying why, with Try Again
        let window = app.windows["Metronome"]
        XCTAssertTrue(
            window.buttons["Try Again"].appears(within: 10), "the window offers Try Again")

        // Act: try again
        window.buttons["Try Again"].click()

        // Assert: the bar's click back
        XCTAssertTrue(
            bar(app).buttons["Start the Click"].appears(within: 5), "the bar's click back")
    }

    /// ⌘K with a click that couldn't reach the speakers opens the
    /// Metronome window, which says why and offers Try Again, rather than
    /// doing nothing.
    @MainActor
    func testCommandKWithAClickThatCantPlayOpensTheMetronome() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.metronomeUnavailableAtFirst = true
        let app = library.launch()
        XCTAssertTrue(
            bar(app).buttons["Click Can't Play"].appears(within: 10),
            "the bar says the click can't play")

        // Act
        app.typeKey("k", modifierFlags: .command)

        // Assert
        XCTAssertTrue(
            app.windows["Metronome"].buttons["Try Again"].appears(within: 10),
            "the Metronome window offers Try Again")
    }
}
