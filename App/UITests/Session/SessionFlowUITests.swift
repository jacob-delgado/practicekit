import XCTest

/// A session belongs to the window: its clock, menu, Focus and summary work
/// on every screen, not only while its own screen shows, and coming back
/// to that screen finds the step as it was left.
final class SessionFlowUITests: UITestCase {
    /// Starts a five-minute session on Song A when `song`, else on the
    /// scale alone, with planned minutes `minute` seconds long.
    @MainActor
    private func startSession(song: Bool = false, minute: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        if let minute { app.launchEnvironment["PRACTICEKIT_UI_TEST_MINUTE"] = minute }
        _ = FixtureLibrary(songs: ["Song A"]).launch(app)
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        if song { app.chooseSong("Song A") } else { app.chooseDrill("Scale") }
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Pause Session"].appears(within: 10))
        return app
    }

    @MainActor
    func testFinishingOnAnotherScreenShowsTheSummaryThere() throws {
        // Arrange: practicing, then over to Play
        let app = startSession()
        app.goToPlay()

        // Act
        app.finishSession()

        // Assert: the summary shows, and once closed the session is over
        XCTAssertTrue(app.sheets.buttons["Done"].appears(within: 5))
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Start a Session…"].appears(within: 5))
    }

    @MainActor
    func testTheSessionPausesFromTheKeyboardOnAnotherScreen() throws {
        // Arrange
        let app = startSession()
        app.goToPlay()

        // Act
        app.typeKey("p", modifierFlags: [.command, .option])

        // Assert
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Resume Session"].appears(within: 5))
    }

    /// The step's time counts on while Play shows, and below zero once
    /// it runs over: in the bar there, then on the step back on Today.
    @MainActor
    func testTheStepsTimeKeepsCountingOnAnotherScreen() throws {
        // Arrange: a planned minute lasts a second; the step is five
        let app = startSession(minute: "1")

        // Act: over to Play
        app.goToPlay()

        // Assert: the bar's countdown runs over while on Play
        let barOver = app.groups["PlayerBar"].descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS ' over' OR value CONTAINS ' over'"))
        XCTAssertTrue(barOver.firstMatch.appears(within: 15))

        // Act: back to the session
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: the step's own countdown says it ran over too
        let stepOver = app.groups["Steps"].staticTexts
            .matching(NSPredicate(format: "label ENDSWITH ' over' OR value ENDSWITH ' over'"))
        XCTAssertTrue(stepOver.firstMatch.appears(within: 5))
    }

    @MainActor
    func testFocusShowsTheSessionAndLeavingItBringsTheSidebarBack() throws {
        // Arrange: on Play
        let app = startSession()
        app.goToPlay()

        // Act: Focus from the bar, then Back
        app.groups["PlayerBar"].buttons["Focus"].click()
        let focused = app.focusReads(on: true)
        app.typeKey("[", modifierFlags: .command)

        // Assert: Focus took the window to the session; Back left both
        XCTAssertTrue(focused)
        XCTAssertTrue(app.outlines["Songs"].appears(within: 5))
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Focus"].appears(within: 5))
    }

    /// Along the way, the type's radio buttons are named once, by their
    /// hidden label, beside Type: (a label named again is joined to it).
    @MainActor
    func testChooseScaleOnAnotherScreenOpensOverTheStep() throws {
        // Arrange: the scale step, then over to Play
        let app = startSession()
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].appears(within: 5))
        app.goToPlay()

        // Act
        app.menuBars.menuBarItems["Session"].click()
        app.menuBars.menuItems["Choose Scale…"].click()

        // Assert: the chooser opens now, over the step it changes
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.appears(within: 5))
        XCTAssertTrue(app.sheets.radioGroups["Type, scales"].exists, "the types named once")
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].appears(within: 5))
    }

    @MainActor
    func testTheSongStopsWhenTheSessionEnds() throws {
        // Arrange: the session's song playing
        let app = startSession(song: true)
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["Pause"].appears(within: 5))

        // Act
        app.finishSession()

        // Assert: it isn't playing under the summary
        XCTAssertTrue(app.sheets.buttons["Done"].appears(within: 5))
        XCTAssertFalse(app.buttons["Pause"].exists)
    }

    @MainActor
    func testStoppingOnTheWarmUpKeepsThePracticeAndGoesBack() throws {
        // Arrange: ten minutes of warm-up, on to it (tune, then warm-up)
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("10 min", song: nil, drills: ["Warm-up"])
        app.typeKey(.rightArrow, modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Warm-up"].appears(within: 5))

        // Act: stop, confirm, close without a rating
        app.stopSession()
        let said = app.descendants(matching: .any).matching(
            NSPredicate(format: "value CONTAINS 'Stopped after' OR label CONTAINS 'Stopped after'")
        )
        .firstMatch.appears(within: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: back on Today, and today counts as practiced
        XCTAssertTrue(said)
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Start a Session…"].appears(within: 5))
        XCTAssertTrue(
            app.staticTexts["1 of the 5 practice days to aim for"].appears(within: 10))
    }

    @MainActor
    func testASessionStartedFromPlayGoesBackToPlay() throws {
        // Arrange: from Play, to Today through the bar
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.goToPlay()
        app.groups["PlayerBar"].buttons["Start a Session…"].click()
        app.startSession(song: nil, drills: ["Scale"])

        // Act
        app.stopSession()
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.checkBoxes["Drive pedal"].appears(within: 5))
    }

    @MainActor
    func testCommandPeriodAsksToStopAndAgainKeepsPracticing() throws {
        // Arrange
        let app = startSession()

        // Act
        app.typeKey(".", modifierFlags: .command)
        let asked = app.staticTexts["Stop the session?"].appears(within: 5)
        try app.auditAccessibility()
        app.typeKey(".", modifierFlags: .command)

        // Assert: asked, then still practicing
        XCTAssertTrue(asked)
        XCTAssertTrue(app.staticTexts["Stop the session?"].disappears(within: 5))
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Pause Session"].exists)
    }

    @MainActor
    func testCommandPeriodInAnotherSheetCancelsThatSheetNotTheSession() throws {
        // Arrange: practicing, with Export open over Song A
        let app = startSession()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Export Practice Mixes"].appears(within: 10))

        // Act
        app.typeKey(".", modifierFlags: .command)

        // Assert: Export closed, and the session didn't ask to stop
        XCTAssertTrue(app.staticTexts["Export Practice Mixes"].disappears(within: 5))
        XCTAssertFalse(app.staticTexts["Stop the session?"].exists)
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Pause Session"].isEnabled)
    }

    /// Starts five minutes on Song 120, its cold run set to 110 of 120 BPM
    /// where it was left off, then made faster, to the next of the
    /// method's 6 BPM steps down from full speed: 114.
    @MainActor
    private func startAColdRunMadeFaster() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song 120"], heldUnderFullSpeed: ("Song 120", 110))
            .launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["92%"].appears(within: 10))
        app.typeKey("=", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 5))
        return app
    }

    /// The only check that the window takes the left-off tempo through
    /// the session's step set-ups (`LoadsTheLeftOffTempo`), not again for
    /// each player made: coming back to the song keeps the tempo chosen.
    /// That each step sets it once, so stepping back to the cold run
    /// keeps it too, is pinned by `StepSetUpsTests.eachStepSetsItsOwnTempoOnce`.
    @MainActor
    func testATempoChosenAfterTheLeftOffTempoStaysOnComingBack() throws {
        // Arrange
        let app = startAColdRunMadeFaster()

        // Act: over to Play, and back
        app.goToPlay()
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: the tempo chosen, not set back to where it was left off,
        // which the step offers instead
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 10))
        XCTAssertTrue(app.buttons["Set 110 BPM"].appears(within: 5))
        XCTAssertFalse(app.staticTexts["92%"].exists)
    }

    /// The only check of the song's own page telling the session it
    /// couldn't open the song (MainWindow's `loaded:`, to
    /// `SessionModel.playerLoaded`). That such a song takes no runs until
    /// a player opens it is pinned by
    /// `SongsPlayableTests.aSongThePlayerCouldntOpenCantPlayUntilItDoes`.
    @MainActor
    func testAPedalOnTheSongsPageMarksNoRunOfASongItCouldntOpen() throws {
        // Arrange: on the Tune step, before any player opened the song,
        // over to its own page, which can't open it
        let app = FixtureLibrary(songs: ["Song Unreadable"]).launch()
        app.startSession("10 min", song: "Song Unreadable")
        XCTAssertTrue(app.buttons["I'll Use My Own Tuner"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Song Unreadable"].click()
        XCTAssertTrue(app.staticTexts["Can't Play “Song Unreadable”"].appears(within: 10))

        // Act: on to the cold run there, Clean as a MIDI pedal sends it,
        // then back to the session
        app.menuBars.menuItems["Next Step"].click()
        app.menuBars.menuItems["Next Step"].click()
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Pedal: Clean"].click()
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: the cold run is still to come, so nothing was recorded
        XCTAssertTrue(
            app.staticTexts[
                "Cold run first: play Song Unreadable once, before practicing it. A miss is normal: it shows what to work on today."
            ].appears(within: 10))
    }

    /// A double-click on Skip This Step, on the step before the last,
    /// where neither step's song can play, moves on to the last step and
    /// no further: Finish and Save comes in its place under the pointer,
    /// and ignores the double-click's second click, as the bar's Finish
    /// does after Next Step (`LayoutUITests`).
    @MainActor
    func testADoubleClickOnSkipThisStepStopsOnTheLastStep() throws {
        // Arrange: Song A's tracks gone, on the step before the last
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("10 min", song: "Song A")
        app.deleteTracksInSettings(of: "Song A")
        let bar = app.groups["PlayerBar"]
        let finish = bar.buttons["Finish and Save"]
        for _ in 0..<20 where !finish.exists {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(finish.appears(within: 5), "the session's last step")
        app.typeKey(.leftArrow, modifierFlags: .command)
        XCTAssertTrue(bar.buttons["Next Step"].appears(within: 5), "the step before the last")
        let skip = app.buttons["Skip This Step"]
        XCTAssertTrue(skip.appears(within: 5), "the step can't play its song")

        // Act
        skip.doubleClick()

        // Assert: on the last step, not finished
        XCTAssertTrue(finish.appears(within: 5), "the double-click moved on a step")
        XCTAssertTrue(
            app.sheets.buttons["Done"].staysAway(for: 2),
            "the double-click's second click didn't finish the session")
        XCTAssertTrue(finish.exists, "still on the last step")
    }

    /// The bar from Tune to Hear it first and back to Tune:
    /// - on Tune, which isn't timed, so the session's time stands still,
    ///   it says why, never reading as stuck at "Session 0:00", and shows
    ///   no count of clean runs;
    /// - on Hear it first, a listen, it shows no count either;
    /// - back on Tune once practice has begun, it says the session's
    ///   time, which VoiceOver hears with "tuning, not timed".
    ///
    /// This is the only check that the bar leaves its count off a kind of
    /// step that counts no runs, its read of `StepKind.countsReps` in
    /// `BarDisplay`; the rule behind it is pinned by
    /// `SessionRunTests.aStepWithoutRepsCountsNone`.
    @MainActor
    func testTheBarOnTuneThenHearItFirstThenTuneAgain() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act: start, on Tune
        app.startSession("10 min", song: "Song A")

        // Assert: not timed, and no count
        XCTAssertTrue(app.buttons["I'll Use My Own Tuner"].appears(within: 10), "on Tune")
        XCTAssertTrue(
            barSays("Tuning, not timed", in: app).appears(within: 5),
            "the bar saying Tune isn't timed")
        XCTAssertFalse(barSays("Session 0:00", in: app).exists, "no clock standing still")
        XCTAssertFalse(
            barSays("clean in a row", in: app).exists, "no count of clean runs on Tune")

        // Act: on to Hear it first
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert: no count there either
        XCTAssertTrue(
            barSays("Step 2 of", in: app).appears(within: 5)
                && barSays("Hear it first", in: app).exists,
            "on Hear it first")
        XCTAssertFalse(
            barSays("clean in a row", in: app).exists, "no count of clean runs on Hear it first")

        // Act: back to Tune once practice has begun
        // Tune's line needs a whole second; the clock rounds, so 0:02 is past it
        XCTAssertTrue(
            barMatches("Session 0:(0[2-9]|[1-5][0-9]), step", in: app).appears(within: 5),
            "practice begun")
        app.typeKey(.leftArrow, modifierFlags: .command)

        // Assert: the session's time, said with "tuning", not timed
        XCTAssertTrue(barSays("Step 1 of", in: app).appears(within: 5), "back on Tune")
        XCTAssertTrue(
            barMatches("Session [1-9][0-9]* seconds?, tuning, not timed", in: app).exists,
            "the session's time since practice began, tuning, not timed")
    }

    /// While the step's song can't play, Return takes no runs, so the bar
    /// shows no count of clean in a row; played with the click instead,
    /// runs count again, and the bar's count comes back. Paused, it stays,
    /// as the runs go on from it once the session resumes.
    ///
    /// The only check that the bar reads whether the step's song can play
    /// (`SessionModel.stepSongBlocksRuns` in `BarDisplay`); that such a
    /// song takes no runs is pinned by
    /// `SongsPlayableTests.aSongWhoseTracksWentCantPlay`.
    @MainActor
    func testTheBarCountsNoRunsWhileTheStepsSongCantPlay() throws {
        // Arrange: Song 120's cold run, then the count
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10), "the song's step")
        app.buttons["Clean"].click()
        let count = barSays("clean in a row", in: app)
        XCTAssertTrue(count.appears(within: 5), "the count after the cold run")

        // Act: the song's tracks deleted
        app.deleteTracksInSettings(of: "Song 120")

        // Assert: no runs, so no count
        let withTheClick = app.buttons["Play It with the Click"]
        XCTAssertTrue(withTheClick.appears(within: 10), "the song can't play")
        XCTAssertFalse(count.exists, "no count while the song can't play")

        // Act: played with the click instead
        withTheClick.click()

        // Assert: runs count again
        XCTAssertTrue(count.appears(within: 5), "the count back with the click")

        // Act: paused
        app.groups["PlayerBar"].buttons["Pause Session"].click()

        // Assert: the count stays
        XCTAssertTrue(app.buttons["Resume Session"].appears(within: 5), "paused")
        XCTAssertTrue(count.exists, "the count kept while paused")
    }

    @MainActor
    func testTheBarCountsTheStepsLoopOnAnotherScreen() throws {
        // Arrange
        let app = twoCleanOfTheChorus()

        // Act: over to Play, the step's player closed, as a pedal leaves it
        app.goToPlay()

        // Assert: still the chorus's two, which the next Clean goes on from
        XCTAssertTrue(barCount(2, in: app).appears(within: 5))
    }

    @MainActor
    func testAPedalWithTheMetronomeWindowInFrontCountsTheStepsLoop() throws {
        // Arrange
        let app = twoCleanOfTheChorus()

        // Act: the Metronome window in front, and Clean there, as a MIDI
        // pedal sends it
        app.typeKey("m", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.windows["Metronome"].appears(within: 5))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Pedal: Clean"].click()

        // Assert: a third clean of the chorus, as the step's player shows it
        XCTAssertTrue(barCount(3, in: app).appears(within: 5))
    }
}

private extension SessionFlowUITests {
    /// The bar's element whose words hold `words`: its display is one
    /// element, which VoiceOver hears whole.
    @MainActor
    func barSays(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.groups["PlayerBar"].descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)
        ).firstMatch
    }

    /// The bar's element whose words match `pattern` somewhere, as
    /// ``barSays(_:in:)`` finds words.
    @MainActor
    func barMatches(_ pattern: String, in app: XCUIApplication) -> XCUIElement {
        let anywhere = "(?s).*\(pattern).*"
        return app.groups["PlayerBar"].descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", anywhere, anywhere)
        ).firstMatch
    }

    /// The bar's figure of `count` clean in a row.
    @MainActor
    func barCount(_ count: Int, in app: XCUIApplication) -> XCUIElement {
        let pattern = "(?s).*\\b\(count),? clean.*"
        return app.groups["PlayerBar"].descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", pattern, pattern)
        ).firstMatch
    }

    /// Song Parts 120's cold run, then two clean of the chorus, looped,
    /// which the bar counts.
    @MainActor
    func twoCleanOfTheChorus() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        app.loopSection("Chorus")
        for _ in 0..<2 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(barCount(2, in: app).appears(within: 5))
        return app
    }
}
