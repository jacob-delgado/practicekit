import XCTest

/// Choosing someone else, as one step in every window: what stops, and
/// what is kept for whom.
final class PersonSwitchUITests: UITestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Waits for the song playing to pass half a minute, and a second
    /// more: time shows in whole minutes, so that much counts as one.
    @MainActor
    private func playPastHalfAMinute(in app: XCUIApplication) {
        XCTAssertTrue(clock(reading: "0:(3[1-9]|[45][0-9])", in: app).appears(within: 45))
    }

    /// The player's clock, reading a time `pattern` matches: the song
    /// position slider's value didn't follow the song as it played.
    @MainActor
    private func clock(reading pattern: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", pattern, pattern)
        ).firstMatch
    }

    @MainActor
    func testChoosingSomeoneElseStopsTheSongAndStartsTheirOwnTime() throws {
        // Arrange: Alex plays a song a minute long for half of it, long
        // enough to count as a minute: time shows in whole minutes
        let app = FixtureLibrary(songs: ["Long Song"]).launch()
        addPerson("Sam", in: app)
        addPerson("Alex", in: app)
        app.outlines["Songs"].staticTexts["Long Song"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(app.buttons["Pause"].appears(within: 10))
        playPastHalfAMinute(in: app)
        let menu = personMenu(in: app)

        // Act: Sam chosen while it plays
        menu.click()
        app.popovers.buttons["Sam"].click()

        // Assert: stopped, and none of Alex's time is Sam's
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        XCTAssertTrue(time(reading: "0 min just playing", in: app))

        // Act: Sam plays as long, then Alex is chosen again and the song
        // opened afresh
        app.buttons["Play"].click()
        playPastHalfAMinute(in: app)
        app.buttons["Pause"].click()
        let samsTime = time(reading: "1 min just playing", in: app)
        menu.click()
        app.popovers.buttons["Alex"].click()
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.outlines["Songs"].staticTexts["Today"].click()
        app.outlines["Songs"].staticTexts["Long Song"].click()

        // Assert: what each played after the switch is their own
        XCTAssertTrue(samsTime, "Sam's playing after the switch is his")
        XCTAssertTrue(time(reading: "1 min just playing", in: app))
    }

    @MainActor
    func testASongOpenAsSomeoneElseIsChosenOpensAgainFromItsStart() throws {
        // Arrange: Alex's song paused a second or more in
        let app = FixtureLibrary(songs: ["Long Song"]).launch()
        addPerson("Sam", in: app)
        addPerson("Alex", in: app)
        app.outlines["Songs"].staticTexts["Long Song"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(clock(reading: "0:0[1-9]", in: app).appears(within: 10))
        app.buttons["Pause"].click()
        let position = app.sliders["Song position"]
        XCTAssertTrue(position.satisfies(NSPredicate(format: "value >= 1"), within: 10))

        // Act
        personMenu(in: app).click()
        app.popovers.buttons["Sam"].click()

        // Assert: Sam's song is at its start
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
        XCTAssertTrue(position.satisfies(NSPredicate(format: "value < 1"), within: 10))
    }

    @MainActor
    func testChoosingSomeoneElseInAnotherWindowStopsTheAmpAndLoadsTheirRig() throws {
        // Arrange: Sam plays through his rig, Drive on, in the first window
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Play"].click()
        let drive = app.checkBoxes["Drive pedal"]
        XCTAssertTrue(drive.appears(within: 5))
        drive.click()
        app.buttons["Turn Amp On"].click()
        XCTAssertTrue(app.buttons["Turn Amp Off"].firstMatch.appears(within: 5))
        let (front, back) = openSecondWindow(in: app)

        // Act: Alex chosen in the new window
        personMenu(in: front).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the first window's amp is off, on Alex's own rig
        XCTAssertTrue(back.buttons["Turn Amp On"].appears(within: 10))
        XCTAssertEqual(back.checkBoxes["Drive pedal"].value as? Int, 0)
    }

    @MainActor
    func testChoosingSomeoneElseInAnotherWindowStopsThePlayAlong() throws {
        // Arrange: Sam's drum groove playing on Play, in the first window
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Play"].click()
        let groove = app.radioButtons["Groove"]
        app.scrollPlay(toShow: groove)
        groove.click()
        app.buttons["Start Groove"].click()
        XCTAssertTrue(app.buttons["Stop Groove"].appears(within: 5))
        let (front, back) = openSecondWindow(in: app)

        // Act: Alex chosen in the new window
        personMenu(in: front).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the groove has stopped in the first window
        waitUntil(personMenu(in: back), reads: "Who's practicing: Alex")
        XCTAssertTrue(back.buttons["Start Groove"].appears(within: 10))
        XCTAssertFalse(back.buttons["Stop Groove"].exists)
    }

    @MainActor
    func testChoosingSomeoneElseLeavesTheSongPlayedAlongWithStopped() throws {
        // Arrange: Sam playing along with a song from Play, guitar part off
        let app = FixtureLibrary(songs: ["Long Song"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Play"].click()
        app.scrollPlay(toShow: app.radioButtons["Song"])
        app.radioButtons["Song"].click()
        let songs = app.descendants(matching: .any)["Songs to play along with"]
        XCTAssertTrue(songs.appears(within: 5))
        app.scrollPlay(toShow: songs.staticTexts["Long Song"])
        songs.staticTexts["Long Song"].click()
        app.buttons["Play with the Guitar Part Off"].click()
        let off = app.staticTexts.matching(
            NSPredicate(
                format:
                    "label BEGINSWITH 'The guitar part is off' OR value BEGINSWITH 'The guitar part is off'"
            )
        ).firstMatch
        XCTAssertTrue(off.appears(within: 10))
        let menu = personMenu(in: app)

        // Act
        menu.click()
        app.popovers.buttons["Alex"].click()

        // Assert: the song opened again for Alex, stopped, guitar part on
        waitUntil(menu, reads: "Who's practicing: Alex")
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        XCTAssertTrue(off.disappears(within: 5), "the guitar part is on")
        XCTAssertFalse(app.buttons["Pause"].exists, "it isn't playing")
    }

    @MainActor
    func testChoosingSomeoneElseStartsTheSpeedTrainersCountAgain() throws {
        // Arrange: Sam one clean run toward a step of two, the click running
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.typeKey("m", modifierFlags: [.command, .shift])
        let metronome = app.windows["Metronome"]
        XCTAssertTrue(metronome.appears(within: 10))
        let name = "Speed trainer: faster after clean runs"
        firstToAppear(metronome.switches[name], or: metronome.checkBoxes[name], within: 2).click()
        metronome.buttons["More Clean Runs"].click()
        metronome.buttons["Start the Click"].click()
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(count(beginning: "1 of 2", in: metronome).appears(within: 5))

        // Act
        personMenu(in: app).click()
        app.popovers.buttons["Alex"].click()

        // Assert: none of Sam's runs count toward Alex's step
        XCTAssertTrue(metronome.buttons["Start the Click"].appears(within: 10))
        XCTAssertTrue(count(beginning: "0 of 2", in: metronome).appears(within: 5))
    }

    @MainActor
    func testChoosingSomeoneElseLeavesTheirPedalsUnblamed() throws {
        // Arrange: Sam's pedal assigned with nothing pressed, said so
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Pedals…"].appears(within: 5))
        app.buttons["Pedals…"].click()
        let assign = app.sheets.buttons["Assign a pedal to Play or pause"]
        XCTAssertTrue(assign.appears(within: 5))
        assign.click()
        let nothing = app.sheets.staticTexts.matching(
            NSPredicate(
                format:
                    "label BEGINSWITH 'Nothing came from a pedal' OR value BEGINSWITH 'Nothing came from a pedal'"
            )
        ).firstMatch
        XCTAssertTrue(nothing.appears(within: 15))
        app.sheets.buttons["Done"].click()

        // Act
        personMenu(in: app).click()
        app.popovers.buttons["Alex"].click()

        // Assert: Alex's pedals say nothing of Sam's
        XCTAssertTrue(app.buttons["Pedals…"].appears(within: 10))
        app.buttons["Pedals…"].click()
        XCTAssertTrue(assign.appears(within: 5))
        XCTAssertFalse(nothing.exists)
        app.sheets.buttons["Done"].click()
    }

    @MainActor
    func testChoosingSomeoneElseInAnotherWindowStopsTheSetlist() throws {
        // Arrange: Sam's setlist playing its first song, a minute long, in
        // the first window
        let app = FixtureLibrary(songs: ["Song Long", "Song B"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Setlists"].click()
        app.buttons["New Setlist…"].click()
        let name = app.sheets.textFields.firstMatch
        XCTAssertTrue(name.appears(within: 5))
        name.click()
        name.typeText("Friday")
        app.typeKey(.return, modifierFlags: [])
        app.buttons["Add Songs…"].click()
        for song in ["Song Long", "Song B"] {
            let tick = app.sheets.checkBoxes[song]
            XCTAssertTrue(tick.appears(within: 5))
            tick.click()
        }
        app.sheets.buttons["Add"].click()
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(app.buttons["Pause"].appears(within: 10))
        XCTAssertTrue(app.buttons["Stop Setlist"].exists)
        let (front, back) = openSecondWindow(in: app)

        // Act: Alex chosen in the new window
        personMenu(in: front).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the first window's setlist has gone, its song stopped.
        // The stop stage stops the run, and the rebuild for Alex lets it
        // go: a run let go can't move on, so either alone passes this.
        waitUntil(personMenu(in: back), reads: "Who's practicing: Alex")
        XCTAssertTrue(back.buttons["Stop Setlist"].disappears(within: 10))
        XCTAssertTrue(back.buttons["Play"].appears(within: 10))
    }

    @MainActor
    func testChoosingSomeoneElseInAnotherWindowClosesTheReportBeingMade() throws {
        // Arrange: Sam's session today has a note, offered to keep private
        // in his report, opened in a second window
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.startSession()
        app.finishSession()
        app.sheets.buttons["Add a Note…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 5))
        app.typeText("Chorus change still slow")
        app.sheets.buttons["Done"].click()
        let (_, back) = openSecondWindow(in: app)
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        let note = app.sheets.checkBoxes.matching(
            NSPredicate(format: "label CONTAINS %@", "Chorus change still slow")
        ).firstMatch
        XCTAssertTrue(note.appears(within: 5))

        // Act: Alex chosen in the first window
        personMenu(in: back).click()
        app.popovers.buttons["Alex"].click()

        // Assert: Sam's report closed, never saved as Alex's
        waitUntil(personMenu(in: app), reads: "Who's practicing: Alex")
        XCTAssertTrue(note.disappears(within: 10))
        XCTAssertFalse(app.sheets.radioButtons["30 Days"].exists)
    }

    @MainActor
    func testASongsTimeGoesWithItsPersonRemovedMidPlay() throws {
        // Arrange: Sam, added after the first person, plays a song a minute
        // long for half of it, long enough to count as a minute
        let app = FixtureLibrary(songs: ["Long Song"]).launch()
        let menu = personMenu(in: app)
        XCTAssertTrue(menu.appears(within: 10))
        let first = menu.label
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Long Song"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(app.buttons["Pause"].appears(within: 10))
        playPastHalfAMinute(in: app)

        // Act: Sam removed in Settings while it plays
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10))
        app.toolbars.buttons["People"].click()
        app.buttons["Remove Sam"].click()
        app.sheets.buttons["Remove Sam"].firstMatch.click()
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the first person practices, the song paused, none of
        // Sam's time theirs, and nothing said it couldn't be saved
        waitUntil(menu, reads: first)
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Today"].click()
        app.outlines["Songs"].staticTexts["Long Song"].click()
        XCTAssertTrue(time(reading: "0 min just playing", in: app))
        XCTAssertFalse(app.descendants(matching: .any)["Library problem"].exists)
    }
}
