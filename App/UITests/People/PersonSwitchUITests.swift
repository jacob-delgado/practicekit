import XCTest

/// Choosing someone else, as one step in every window: what stops, and
/// what is kept for whom.
///
/// Each test reads what the screen shows once someone else is chosen, so
/// a sound stopped at a later stage than its own passes it too; the
/// stages' order is pinned only by `PersonSwitcherTests`, over
/// participants of its own. Where each participant in a switch
/// (`PersonSwitchParticipant`) is shown at work: the window's
/// (`WindowModels`) in the song, amp and groove, song played along with,
/// setlist and report tests here, and the looper in
/// `LooperUITests.testChoosingSomeoneElseLetsTheLayersGo`; the
/// metronome's and the pedals' in their tests here; the tuner's in
/// `LaunchTunerUITests.testAGuitarTunedAtLaunchIsStillPlannedToTuneForSomeoneElse`;
/// the Review window's in
/// `WhoIsPracticingUITests.testChoosingSomeoneElseStopsTheTakeAndSignsAsThem`;
/// the library problems' (`PeopleModel`'s `ProblemsPart`) in none.
final class PersonSwitchUITests: UITestCase {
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

    /// Also checks that a song paused past its start opens again at its
    /// start for the person chosen.
    @MainActor
    func testChoosingSomeoneElseStopsTheSongAndStartsTheirOwnTime() throws {
        // Arrange: Alex plays a song a minute long for half of it, long
        // enough to count as a minute: time shows in whole minutes
        let app = FixtureLibrary(songs: ["Long Song"], people: ["Sam", "Alex"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Alex")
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
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "the song stopped")
        XCTAssertTrue(time(reading: "0 min just playing", in: app), "none of Alex's time is Sam's")

        // Act: Sam plays as long, and pauses
        app.buttons["Play"].click()
        playPastHalfAMinute(in: app)
        app.buttons["Pause"].click()

        // Assert: paused past its start, Sam's minute his own
        let position = app.sliders["Song position"]
        XCTAssertTrue(
            position.satisfies(within: 10) { ($0.value as? Double ?? 0) >= 1 },
            "paused past its start")
        XCTAssertTrue(time(reading: "1 min just playing", in: app), "Sam's minute is his own")

        // Act: Alex chosen again
        menu.click()
        app.popovers.buttons["Alex"].click()

        // Assert: the song open again for Alex at its start, with Alex's
        // own minute, none of Sam's
        waitUntil(menu, reads: "Who's practicing: Alex")
        XCTAssertTrue(
            position.satisfies(within: 10) { ($0.value as? Double ?? 1) < 1 },
            "Alex's song opens at its start")
        XCTAssertTrue(time(reading: "1 min just playing", in: app), "Alex's minute is his own")
    }

    /// Once Alex is chosen in another window, the first window's amp and
    /// groove are off, on Alex's rig; both are playing when Alex is
    /// chosen. The building stage stops them too (`PlayModel.follow`, and
    /// the play-along's view going with the screen built anew for Alex),
    /// so this passes without the stopping stage's own calls.
    @MainActor
    func testChoosingSomeoneElseInAnotherWindowStopsTheAmpAndGrooveAndLoadsTheirRig() throws {
        // Arrange: Sam plays through his rig, Drive on, with a drum groove
        // playing along, in the first window. The groove starts first, as
        // `scrollPlay` finds Play's page by its Turn Amp On.
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex", "Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
        app.outlines["Songs"].staticTexts["Play"].click()
        let drive = app.checkBoxes["Drive pedal"]
        XCTAssertTrue(drive.appears(within: 5))
        drive.click()
        let groove = app.radioButtons["Groove"]
        app.scrollPlay(toShow: groove)
        groove.click()
        app.buttons["Start Groove"].click()
        XCTAssertTrue(app.buttons["Stop Groove"].appears(within: 5))
        app.scrollPlay(toShow: app.buttons["Turn Amp On"])
        app.buttons["Turn Amp On"].click()
        XCTAssertTrue(app.buttons["Turn Amp Off"].firstMatch.appears(within: 5))
        XCTAssertTrue(app.buttons["Stop Groove"].exists, "the groove plays on with the amp")
        let (front, back) = openSecondWindow(in: app)

        // Act: Alex chosen in the new window
        personMenu(in: front).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the first window's amp and groove are off, on Alex's own
        // rig
        waitUntil(personMenu(in: back), reads: "Who's practicing: Alex")
        XCTAssertTrue(back.buttons["Turn Amp On"].appears(within: 10), "the amp is off")
        XCTAssertEqual(
            back.checkBoxes["Drive pedal"].value as? Int, 0, "Alex's rig has Drive off")
        XCTAssertTrue(back.buttons["Start Groove"].appears(within: 10), "the groove can start")
        XCTAssertFalse(back.buttons["Stop Groove"].exists, "the groove stopped")
    }

    @MainActor
    func testChoosingSomeoneElseLeavesTheSongPlayedAlongWithStopped() throws {
        // Arrange: Sam playing along with a song from Play, guitar part off
        let app = FixtureLibrary(songs: ["Long Song"], people: ["Alex", "Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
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
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex", "Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
        app.typeKey("m", modifierFlags: [.command, .shift])
        let metronome = app.windows["Metronome"]
        XCTAssertTrue(metronome.appears(within: 10))
        metronome.toggle(named: "Speed trainer: faster after clean runs").click()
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
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex", "Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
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

    /// Each person's General settings are their own: Ana's step chime
    /// turned off and her guitar in a stereo pedal leave Sam's as they
    /// were, and come back with her. The pane says whose they are.
    @MainActor
    func testEachPersonsGeneralSettingsAreTheirOwn() throws {
        // Arrange: Ana practicing, an interface with two inputs, General open
        var library = FixtureLibrary(songs: ["Song A"], people: ["Sam", "Ana"])
        library.inputHasTwo = true
        let app = library.launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Ana")
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows["com_apple_SwiftUI_Settings_window"]
        XCTAssertTrue(settings.toolbars.buttons["General"].appears(within: 10))
        settings.toolbars.buttons["General"].click()
        let chime = settings.toggle(named: "Chime when a step's time is up")
        let stereo = settings.radioButtons["Stereo Pedal"]
        let inputOne = settings.radioButtons["Input 1"]
        XCTAssertTrue(Self.text("For Ana", in: settings).appears(within: 5))

        // Act: Ana's chime off, her guitar in a stereo pedal
        chime.click()
        stereo.click()

        // Assert: hers changed
        XCTAssertTrue(chime.satisfies(within: 5) { $0.value as? Int == 0 }, "Ana's chime off")
        XCTAssertTrue(stereo.satisfies(within: 5) { $0.value as? Int == 1 }, "Ana's pedal")

        // Act: Sam chosen
        menu.click()
        app.popovers.buttons["Sam"].click()
        waitUntil(menu, reads: "Who's practicing: Sam")

        // Assert: Sam's as they were
        XCTAssertTrue(Self.text("For Sam", in: settings).appears(within: 10), "says whose")
        XCTAssertTrue(chime.satisfies(within: 5) { $0.value as? Int == 1 }, "Sam's chime on")
        XCTAssertTrue(inputOne.satisfies(within: 5) { $0.value as? Int == 1 }, "Sam's input 1")

        // Act: Ana again
        menu.click()
        app.popovers.buttons["Ana"].click()
        waitUntil(menu, reads: "Who's practicing: Ana")

        // Assert: hers back
        XCTAssertTrue(Self.text("For Ana", in: settings).appears(within: 10))
        XCTAssertTrue(chime.satisfies(within: 5) { $0.value as? Int == 0 }, "Ana's chime off")
        XCTAssertTrue(stereo.satisfies(within: 5) { $0.value as? Int == 1 }, "Ana's pedal")
    }

    /// The text `words` in `window`, read as its label or, as macOS 27.0
    /// reads some, its value.
    @MainActor
    private static func text(_ words: String, in window: XCUIElement) -> XCUIElement {
        // The first bound, not `firstMatch`, which never finds a Settings
        // section's header though the query counts it.
        window.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).element(boundBy: 0)
    }

    @MainActor
    func testChoosingSomeoneElseInAnotherWindowStopsTheSetlist() throws {
        // Arrange: Sam's setlist playing its first song, a minute long, in
        // the first window
        let app = FixtureLibrary(songs: ["Song Long", "Song B"], people: ["Alex", "Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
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
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex", "Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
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

    /// Removing the person practicing while their song plays leaves the
    /// first person practicing, the song stopped, none of the removed
    /// person's time the first person's, and nothing said unsaved.
    ///
    /// It can't see the order `PeopleModel.remove` keeps, someone else
    /// chosen before the removal: the time of someone removed is dropped
    /// either way (`SongStatusModel.recordPlay`). Their sessions ending
    /// first is
    /// `SettingsUITests.testRemovingThePersonPracticingEndsTheirSessionSafely`'s.
    /// The order is in `PeopleModel`, in the app target, which has no unit
    /// tests; issue #327 moves it into the package to pin it there.
    @MainActor
    func testASongsTimeGoesWithItsPersonRemovedMidPlay() throws {
        // Arrange: Sam, added after the first person, who is named for the
        // Mac's user, plays a song a minute long for half of it, long
        // enough to count as a minute
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? "Me"
        let app = FixtureLibrary(songs: ["Long Song"], people: ["Sam"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Sam")
        app.outlines["Songs"].staticTexts["Long Song"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(app.buttons["Pause"].appears(within: 10))
        playPastHalfAMinute(in: app)

        // Act: Sam removed in Settings while it plays
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10))
        app.toolbars.buttons["People"].click()
        remove("Sam", in: app)
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the first person, the only one left, practices, the song
        // paused, none of Sam's time theirs, and nothing said it couldn't
        // be saved
        waitUntil(menu, reads: "Who's practicing: \(first)")
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Today"].click()
        app.outlines["Songs"].staticTexts["Long Song"].click()
        XCTAssertTrue(time(reading: "0 min just playing", in: app))
        XCTAssertFalse(app.descendants(matching: .any)["Library problem"].exists)
    }
}
