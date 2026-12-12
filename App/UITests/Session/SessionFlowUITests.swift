import XCTest

/// A session belongs to the window: its clock, menu, Focus and summary work
/// on every screen, not only while its own screen shows, and coming back
/// to that screen finds the step as it was left.
final class SessionFlowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Starts a five-minute session on Song A when `song`, else on the
    /// scale alone, with planned minutes `minute` seconds long.
    @MainActor
    private func startSession(song: Bool = false, minute: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        if let minute { app.launchEnvironment["PRACTICEKIT_UI_TEST_MINUTE"] = minute }
        _ = FixtureLibrary(songs: ["Song A"]).launch(app)
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        if song { app.chooseSong("Song A") } else { app.chooseDrill("Scale") }
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Pause Session"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func goToPlay(_ app: XCUIApplication) {
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testFinishingOnAnotherScreenShowsTheSummaryThere() throws {
        // Arrange: practicing, then over to Play
        let app = startSession()
        goToPlay(app)

        // Act
        app.finishSession()

        // Assert: the summary shows, and once closed the session is over
        XCTAssertTrue(app.sheets.buttons["Done"].waitForExistence(timeout: 5))
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Start a Session…"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheSessionPausesFromTheKeyboardOnAnotherScreen() throws {
        // Arrange
        let app = startSession()
        goToPlay(app)

        // Act
        app.typeKey("p", modifierFlags: [.command, .option])

        // Assert
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Resume Session"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheStepsTimeKeepsCountingOnAnotherScreen() throws {
        // Arrange: a planned minute lasts a second; the step is five
        let app = startSession(minute: "1")

        // Act
        goToPlay(app)

        // Assert: the bar's countdown runs over while on Play
        let over = app.groups["PlayerBar"].descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS ' over' OR value CONTAINS ' over'"))
        XCTAssertTrue(over.firstMatch.waitForExistence(timeout: 15))
    }

    @MainActor
    func testFocusShowsTheSessionAndLeavingItBringsTheSidebarBack() throws {
        // Arrange: on Play
        let app = startSession()
        goToPlay(app)

        // Act: Focus from the bar, then Back
        app.groups["PlayerBar"].buttons["Focus"].click()
        let focused = app.focusReads(on: true)
        app.typeKey("[", modifierFlags: .command)

        // Assert: Focus took the window to the session; Back left both
        XCTAssertTrue(focused)
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Focus"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testChooseScaleOnAnotherScreenOpensOverTheStep() throws {
        // Arrange: the scale step, then over to Play
        let app = startSession()
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].waitForExistence(timeout: 5))
        goToPlay(app)

        // Act
        app.menuBars.menuBarItems["Session"].click()
        app.menuBars.menuItems["Choose Scale…"].click()

        // Assert: the chooser opens now, over the step it changes
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.waitForExistence(timeout: 5))
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheSongStopsWhenTheSessionEnds() throws {
        // Arrange: the session's song playing
        let app = startSession(song: true)
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))

        // Act
        app.finishSession()

        // Assert: it isn't playing under the summary
        XCTAssertTrue(app.sheets.buttons["Done"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Pause"].exists)
    }

    @MainActor
    func testStoppingOnTheWarmUpKeepsThePracticeAndGoesBack() throws {
        // Arrange: ten minutes of warm-up, on to it (tune, then warm-up)
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("10 min", song: nil, drills: ["Warm-up"])
        app.typeKey(.rightArrow, modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Warm-up"].waitForExistence(timeout: 5))

        // Act: stop, confirm, close without a rating
        app.stopSession()
        let said = app.descendants(matching: .any).matching(
            NSPredicate(format: "value CONTAINS 'Stopped after' OR label CONTAINS 'Stopped after'")
        )
        .firstMatch.waitForExistence(timeout: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: back on Today, and today counts as practiced
        XCTAssertTrue(said)
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Start a Session…"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.staticTexts["1 of the 5 practice days to aim for"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testASessionStartedFromPlayGoesBackToPlay() throws {
        // Arrange: from Play, to Today through the bar
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        goToPlay(app)
        app.groups["PlayerBar"].buttons["Start a Session…"].click()
        app.startSession(song: nil, drills: ["Scale"])

        // Act
        app.stopSession()
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCommandPeriodAsksToStopAndAgainKeepsPracticing() throws {
        // Arrange
        let app = startSession()

        // Act
        app.typeKey(".", modifierFlags: .command)
        let asked = app.staticTexts["Stop the session?"].waitForExistence(timeout: 5)
        try app.auditAccessibility()
        app.typeKey(".", modifierFlags: .command)

        // Assert: asked, then still practicing
        XCTAssertTrue(asked)
        XCTAssertTrue(app.staticTexts["Stop the session?"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Pause Session"].exists)
    }

    @MainActor
    func testCommandPeriodInAnotherSheetCancelsThatSheetNotTheSession() throws {
        // Arrange: practicing, with Export open over Song A
        let app = startSession()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Export Practice Mixes"].waitForExistence(timeout: 10))

        // Act
        app.typeKey(".", modifierFlags: .command)

        // Assert: Export closed, and the session didn't ask to stop
        XCTAssertTrue(app.staticTexts["Export Practice Mixes"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Stop the session?"].exists)
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Pause Session"].isEnabled)
    }

    @MainActor
    func testWhoIsPracticingCantChangeMidSession() throws {
        // Act
        let app = startSession()

        // Assert
        let menu = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertFalse(menu.isEnabled)
    }

    /// Starts a session on Song 120, `length` long with `drills`, on to
    /// its cold run `after` steps in, set to 110 of 120 BPM where it was
    /// left off, then made faster, to the next of the method's 6 BPM steps
    /// down from full speed: 114.
    @MainActor
    private func startAColdRunMadeFaster(
        _ length: String = "5 min", drills: [String] = [], after: Int = 0
    ) -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song 120"], heldUnderFullSpeed: ("Song 120", 110))
            .launch()
        app.startSession(length, song: "Song 120", drills: drills)
        for _ in 0..<after { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.staticTexts["92%"].waitForExistence(timeout: 10))
        app.typeKey("=", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    func testATempoChosenAfterTheLeftOffTempoStaysOnComingBack() throws {
        // Arrange
        let app = startAColdRunMadeFaster()

        // Act: over to Play, and back
        goToPlay(app)
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: the tempo chosen, not set back to where it was left off
        XCTAssertTrue(app.staticTexts["95%"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["92%"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testATempoChosenAfterTheLeftOffTempoStaysOnStepsBackToIt() throws {
        // Arrange: the cold run after tuning and hearing the song, then its
        // chord changes
        let app = startAColdRunMadeFaster("15 min", drills: ["Chord changes"], after: 2)

        // Act: on to the changes, and back
        app.typeKey(.rightArrow, modifierFlags: .command)
        XCTAssertTrue(app.buttons["Add Chords…"].waitForExistence(timeout: 5))
        app.typeKey(.leftArrow, modifierFlags: .command)

        // Assert: the tempo chosen, not set back to where it was left off
        XCTAssertTrue(app.staticTexts["95%"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["92%"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testAPedalOnAnotherScreenMarksNoRunOfASongWhoseTracksWentThere() throws {
        // Arrange: on Song A's step, then over to Play, where Song A's
        // separated tracks are deleted in Settings
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        goToPlay(app)
        app.deleteTracksInSettings(of: "Song A")

        // Act: Clean, as a MIDI pedal sends it, then back to the session
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Pedal: Clean"].click()
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: the cold run is still to come, so nothing was recorded
        XCTAssertTrue(app.buttons["Import Again…"].waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.staticTexts[
                "Cold run first: play Song A once, before practicing it. A miss is normal: it shows what to work on today."
            ].exists)
    }

    @MainActor
    func testAPedalOnTheSongsPageMarksNoRunOfASongItCouldntOpen() throws {
        // Arrange: on the Tune step, before any player opened the song,
        // over to its own page, which can't open it
        let app = FixtureLibrary(songs: ["Song Unreadable"]).launch()
        app.startSession("10 min", song: "Song Unreadable")
        XCTAssertTrue(app.buttons["I'll Use My Own Tuner"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Song Unreadable"].click()
        XCTAssertTrue(app.staticTexts["Can't Play This Song"].waitForExistence(timeout: 10))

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
            ].waitForExistence(timeout: 10))
    }

    /// The bar's figure of `count` clean in a row.
    @MainActor
    private func barCount(_ count: Int, in app: XCUIApplication) -> XCUIElement {
        let pattern = "(?s).*\\b\(count),? clean.*"
        return app.groups["PlayerBar"].descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", pattern, pattern)
        ).firstMatch
    }

    /// Song Parts 120's cold run, then two clean of the chorus, looped,
    /// which the bar counts.
    @MainActor
    private func twoCleanOfTheChorus() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        app.loopSection("Chorus")
        for _ in 0..<2 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(barCount(2, in: app).waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    func testTheBarCountsTheStepsLoopOnAnotherScreen() throws {
        // Arrange
        let app = twoCleanOfTheChorus()

        // Act: over to Play, the step's player closed, as a pedal leaves it
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))

        // Assert: still the chorus's two, which the next Clean goes on from
        XCTAssertTrue(barCount(2, in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testAPedalWithTheMetronomeWindowInFrontCountsTheStepsLoop() throws {
        // Arrange
        let app = twoCleanOfTheChorus()

        // Act: the Metronome window in front, and Clean there, as a MIDI
        // pedal sends it
        app.typeKey("m", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.windows["Metronome"].waitForExistence(timeout: 5))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Pedal: Clean"].click()

        // Assert: a third clean of the chorus, as the step's player shows it
        XCTAssertTrue(barCount(3, in: app).waitForExistence(timeout: 5))
    }
}
