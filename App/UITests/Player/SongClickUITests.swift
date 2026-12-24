import XCTest

/// The song's click in the player's controls and the bar (docs/design.md,
/// *Bottom of every screen*): the beats in a bar and where the accent
/// falls, as the click plays them, the bar's − and + beside it, the
/// song's Slower and Faster, and a step's click giving way to it.
final class SongClickUITests: UITestCase {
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

    /// A screen wide enough for the bar to show the click in full.
    private static let wide = "1600x1000"

    /// The accent moved to the last of 4 clicks stays in a bar of 3, on
    /// its first click.
    ///
    /// The only check of the player's Click row (`PlayerControls`): its
    /// Beats in a bar, bound to `PlayerModel.beatsPerBar`, its Move
    /// Accent (`PlayerModel.moveAccent`) and the place it shows;
    /// ClickBarTests.theAccentStaysInAShorterBarAndReturnsWithTheLongerOne
    /// pins the rule.
    @MainActor
    func testTheAccentStaysInTheBarWhenTheBarIsShorter() throws {
        // Arrange: the long song's click on, its accent moved to the last
        // of 4
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let click = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(click.appears(within: 30))
        click.click()
        let moveAccent = app.buttons["Move Accent"]
        XCTAssertTrue(moveAccent.appears(within: 5))
        for _ in 0..<3 { moveAccent.click() }
        XCTAssertTrue(app.staticTexts["Accent on click 4 of 4"].appears(within: 5))

        // Act
        app.radioButtons["3"].click()

        // Assert: on the click the engine accents, the first of 3
        XCTAssertTrue(app.staticTexts["Accent on click 1 of 3"].appears(within: 5))
    }

    /// Under the player's sheets Playback › Move Accent is dimmed, as the
    /// menu's other items for the song behind it are.
    @MainActor
    func testMoveAccentIsDimmedUnderSongTempo() throws {
        // Arrange: the long song's click on
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let click = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(click.appears(within: 30))
        click.click()
        XCTAssertTrue(app.buttons["Move Accent"].appears(within: 5))

        // Act: the menu with the song in front
        let withTheSong = app.enabledItems(in: "Playback", of: ["Move Accent"])

        // Assert: offered
        XCTAssertEqual(withTheSong, ["Move Accent"])

        // Act: the menu with Song Tempo open over the song
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))
        let underTheSheet = app.enabledItems(in: "Playback", of: ["Move Accent"])

        // Assert: dimmed
        XCTAssertEqual(underTheSheet, [])
        sheet.buttons["Not Now"].click()
    }

    @MainActor
    func testPlusOnASongsClickPlaysTheSongFaster() throws {
        // Arrange: the song open, its beats found, its click's tempo shown
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].appears(within: 30))
        let tempo = click(app, saying: "Click off: about")
        XCTAssertTrue(tempo.appears(within: 5))
        let before = tempo.label

        // Act: faster
        bar(app).buttons["Song Faster"].click()

        // Assert: faster: the song's speed up, and its click's tempo with it
        let moved = NSPredicate(
            format: "label BEGINSWITH 'Click off: about' AND label != %@", before)
        XCTAssertTrue(bar(app).buttons.matching(moved).firstMatch.appears(within: 5))
        XCTAssertFalse(bar(app).buttons["Click Faster"].exists)

        // Act: slower
        bar(app).buttons["Song Slower"].click()

        // Assert: slower: back to the speed, and the tempo, it had
        XCTAssertTrue(bar(app).buttons[before].appears(within: 5))
    }

    /// − and + beside a song's click are the Playback menu's Slower and
    /// Faster, named Song Slower and Song Faster, which can't go past the
    /// speed's limits.
    ///
    /// The only check that the bar's + is dimmed where the speed can't
    /// go faster (`ClickControls`, through `PlayerModel.canNudgeSpeed`);
    /// SpeedNudgeTests.aPressStopsAtTheSlidersEnds pins the limits.
    @MainActor
    func testAtTheFastestSpeedPlusBesideASongsClickIsDisabled() throws {
        // Arrange: the song open, its beats found, its click's tempo shown
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].appears(within: 30))
        XCTAssertTrue(click(app, saying: "Click off: about").appears(within: 5))

        // Act: the menu's Faster to the fastest, 1.25×
        for _ in 0..<6 { app.typeKey("=", modifierFlags: []) }

        // Assert
        let faster = bar(app).buttons["Song Faster"]
        XCTAssertTrue(faster.appears(within: 5))
        XCTAssertFalse(faster.isEnabled)
        XCTAssertTrue(bar(app).buttons["Song Slower"].isEnabled)
    }

    /// Two clicks are never heard at once: a step's click gives way to the
    /// song's own while a song with found beats plays, and comes back at
    /// pause.
    ///
    /// The only check of a step's click beside a song playing on its
    /// beats as the bar says it (`ClickControls`, "Step's click at
    /// pause"), here to VoiceOver alone, as CI's window leaves the bar
    /// no room for the line beside the click; in words, the Metronome
    /// window says it (`MetronomeView`'s `SongClickRow`); and of the
    /// display's BPM beside a song in such a step (`BarDisplay`), the
    /// step's click's but while the song plays;
    /// ClickHandOffSequenceTests.aStepsClickGivesWayToTheSongsWhileItPlaysAndComesBackAtPause
    /// pins the rule.
    @MainActor
    func testAStepsClickGivesWayWhileASongPlaysAndComesBackAtPause() throws {
        // Arrange: the scale step clicking at 80
        let app = FixtureLibrary(songs: ["Song Long"], screen: FixtureLibrary.screenAsWideAsCIs)
            .launch()
        app.startSession(song: nil, drills: ["Scale"])
        XCTAssertTrue(click(app, saying: "Click: 80 BPM").appears(within: 5), "the step's click")

        // Act: a song with found beats open, its own click off
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].appears(within: 30), "beats found")

        // Assert: beside the song paused, the step's click still heard,
        // and the display's BPM the step's click's, the step's exercise
        XCTAssertTrue(bar(app).buttons["Stop the Click"].exists, "the step's click heard")
        XCTAssertTrue(
            display(app, matching: Self.stepsTempo).appears(within: 5),
            "beside the song, the display's BPM is the step's click's")

        // Act: play
        app.typeKey(" ", modifierFlags: [])

        // Assert: playing: the song's click, off, shown; the step's silent
        // until pause, so the button says nothing is heard
        let songs = click(app, saying: "Step's click at pause: 80 BPM")
        XCTAssertTrue(songs.appears(within: 10), "the bar says the step's click comes at pause")
        XCTAssertTrue(bar(app).buttons["Start the Click"].exists, "no click heard")
        XCTAssertFalse(
            click(app, saying: "Click: 80 BPM").exists, "never says the step's click is heard")
        XCTAssertFalse(
            display(app, matching: Self.stepsTempo).exists, "the display's BPM is the song's")

        // Act: the Metronome window
        app.typeKey("m", modifierFlags: [.command, .shift])

        // Assert: it says the step's click comes at pause, in words on it
        let metronome = app.windows["Metronome"]
        let atPause = "Step's click at pause: 80 BPM"
        XCTAssertTrue(
            metronome.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", atPause, atPause)
            ).firstMatch.appears(within: 5),
            "the Metronome window says the step's click comes at pause")

        // Act: closed, the song's window in front again
        app.typeKey("w", modifierFlags: .command)

        // Assert: closed
        XCTAssertTrue(metronome.disappears(within: 5), "the Metronome window closes")

        // Act: pause
        app.typeKey(" ", modifierFlags: [])

        // Assert: paused: the step's click back
        XCTAssertTrue(
            click(app, saying: "Click: 80 BPM").appears(within: 5), "the step's click is back")
        XCTAssertTrue(bar(app).buttons["Stop the Click"].exists, "heard")
        XCTAssertTrue(
            display(app, matching: Self.stepsTempo).appears(within: 5),
            "the display's BPM the step's click's again")
    }

    /// The display's BPM as the step's click's, said as the click's.
    private static let stepsTempo = "(?s).*Click at 80 BPM.*"

    /// The bar's element, the display among them, whose words match
    /// `pattern`.
    @MainActor
    private func display(_ app: XCUIApplication, matching pattern: String) -> XCUIElement {
        bar(app).descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", pattern, pattern)
        ).firstMatch
    }
}
