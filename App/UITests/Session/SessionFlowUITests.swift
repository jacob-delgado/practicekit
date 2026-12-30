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

    /// On Today, the bar's Start a Session… starts the plan Today shows,
    /// as Today's Start Session does: elsewhere it goes to Today to plan.
    @MainActor
    func testTheBarsStartASessionOnTodayStartsItsPlan() throws {
        // Arrange: a plan on Today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.chooseDrill("Scale")
        app.descendants(matching: .any)["5 min"].firstMatch.click()

        // Act
        app.groups["PlayerBar"].buttons["Start a Session…"].click()

        // Assert
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Pause Session"].appears(within: 10),
            "the session started")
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

        // Assert: back on the song's step, where the pedal was pressed,
        // nothing was recorded, which would say how the cold run went
        XCTAssertTrue(app.groups["Steps"].appears(within: 10), "back in the session")
        XCTAssertTrue(
            app.staticTexts["Can't Play “Song Unreadable”"].appears(within: 10),
            "back on the song's step")
        XCTAssertTrue(app.buttons["Clean"].exists, "on the step whose runs the pedal marks")
        let said = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Cold run: ", "Cold run: ")
        XCTAssertTrue(
            app.staticTexts.matching(said).firstMatch.staysAway(for: 1),
            "no cold run recorded by the pedal")
    }

    /// A double-click on Skip This Step, on the step before the last,
    /// where neither step's song can play, moves on to the last step and
    /// no further: the page's Finish and Save comes in its place under the
    /// pointer, and ignores the double-click's second click, as the bar's
    /// Finish does after Next Step (`LayoutUITests`). Along the way, the
    /// page's sentence ends on what its button does: skipping the step,
    /// then finishing the session.
    @MainActor
    func testADoubleClickOnSkipThisStepStopsOnTheLastStep() throws {
        // Arrange: Song A's tracks gone
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("10 min", song: "Song A")
        app.deleteTracksInSettings(of: "Song A")
        let bar = app.groups["PlayerBar"]
        let finish = bar.buttons["Finish and Save"]

        // Act: on to the last step, then back to the step before it
        for _ in 0..<20 where !finish.exists {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(finish.appears(within: 5), "the session's last step")
        app.typeKey(.leftArrow, modifierFlags: .command)

        // Assert: its page says what Skip This Step does
        XCTAssertTrue(bar.buttons["Next Step"].appears(within: 5), "the step before the last")
        let skip = app.buttons["Skip This Step"]
        XCTAssertTrue(skip.appears(within: 5), "the step can't play its song")
        XCTAssertTrue(pageSays(endingWith: "or skip this step.", in: app), "skipping, said")

        // Act: a double-click on Skip This Step
        skip.doubleClick()

        // Assert: on the last step, not finished
        XCTAssertTrue(finish.appears(within: 5), "the double-click moved on a step")
        XCTAssertTrue(
            app.sheets.buttons["Done"].staysAway(for: 2),
            "the double-click's second click didn't finish the session")
        XCTAssertTrue(finish.exists, "still on the last step")
        let finishes = app.buttons.matching(NSPredicate(format: "label == 'Finish and Save'"))
        XCTAssertEqual(finishes.count, 2, "the page's Finish and Save, where Skip This Step was")
        XCTAssertTrue(pageSays(endingWith: "or finish the session.", in: app), "finishing, said")
    }
}

private extension SessionFlowUITests {
    /// Whether a text of the window's ends with `words`, as macOS gives
    /// them as its label or its value.
    @MainActor
    func pageSays(endingWith words: String, in app: XCUIApplication) -> Bool {
        app.staticTexts.matching(
            NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", words, words)
        ).firstMatch.exists
    }
}
