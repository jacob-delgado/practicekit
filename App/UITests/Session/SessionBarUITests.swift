import XCTest

/// The session's bar as the session goes: its clock and its count of
/// clean in a row, on the step's own screen and on others.
final class SessionBarUITests: UITestCase {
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

    /// While the step's song can't play, Return takes no runs, so neither
    /// the bar nor the coach beside the song's page shows a count of clean
    /// in a row, and the marks say why they take none; played with the
    /// click instead, runs count again, and both counts come back.
    /// Paused, they stay, as the runs go on from them once the session
    /// resumes.
    ///
    /// With the next test, the only check that the bar and the coach read
    /// whether the step's song can play (`SessionModel.asksForRuns`); that
    /// such a song takes no runs is pinned by
    /// `SongsPlayableTests.aSongWhoseTracksWentCantPlay`.
    @MainActor
    func testTheBarAndTheCoachCountNoRunsWhileTheStepsSongCantPlay() throws {
        // Arrange: Song 120's cold run, then the count
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10), "the song's step")
        app.buttons["Clean"].click()
        let count = barSays("clean in a row", in: app)
        let dots = coachSays("clean in a row", in: app)
        XCTAssertTrue(count.appears(within: 5), "the bar's count after the cold run")
        XCTAssertTrue(dots.exists, "the coach's count after the cold run")

        // Act: the song's tracks deleted
        app.deleteTracksInSettings(of: "Song 120")

        // Assert: no runs, so no count in either, and the marks say why
        let withTheClick = app.buttons["Play It with the Click"]
        XCTAssertTrue(withTheClick.appears(within: 10), "the song can't play")
        XCTAssertFalse(count.exists, "no count on the bar while the song can't play")
        XCTAssertFalse(dots.exists, "no count in the coach while the song can't play")
        let why = app.staticTexts["No runs count while Song 120 can't play."]
        XCTAssertTrue(why.exists, "why Clean and Miss take no runs")

        // Act: played with the click instead
        withTheClick.click()

        // Assert: runs count again
        XCTAssertTrue(count.appears(within: 5), "the bar's count back with the click")
        XCTAssertTrue(dots.exists, "the coach's count back with the click")
        XCTAssertFalse(why.exists, "no word of runs not counting with the click")

        // Act: paused
        app.groups["PlayerBar"].buttons["Pause Session"].click()

        // Assert: the counts stay
        XCTAssertTrue(app.buttons["Resume Session"].appears(within: 5), "paused")
        XCTAssertTrue(count.exists, "the bar's count kept while paused")
        XCTAssertTrue(dots.exists, "the coach's count kept while paused")
    }

    /// Before the day's cold run, while the step's song can't play,
    /// neither the bar nor the coach asks for the cold run: the bar leaves
    /// the count's place empty, not "Cold run", and the coach says nothing
    /// of playing it, as the song's page says what to do instead. Played
    /// with the click, both ask for it again.
    @MainActor
    func testTheBarAndTheCoachAskForNoColdRunWhileTheStepsSongCantPlay() throws {
        // Arrange: Song 120's cold run asked for
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        let onTheBar = barSays("Cold run", in: app)
        let asked = coachStarts("Cold run first:", in: app)
        XCTAssertTrue(onTheBar.appears(within: 10), "the bar asking for the cold run")
        XCTAssertTrue(asked.exists, "the coach asking for the cold run")

        // Act: the song's tracks deleted
        app.deleteTracksInSettings(of: "Song 120")

        // Assert: neither asks for it
        let withTheClick = app.buttons["Play It with the Click"]
        XCTAssertTrue(withTheClick.appears(within: 10), "the song can't play")
        XCTAssertFalse(onTheBar.exists, "no cold run on the bar while the song can't play")
        XCTAssertFalse(asked.exists, "no cold run asked in the coach while the song can't play")

        // Act: played with the click instead
        withTheClick.click()

        // Assert: both ask for it again
        XCTAssertTrue(onTheBar.appears(within: 5), "the bar's cold run back with the click")
        XCTAssertTrue(asked.exists, "the coach's cold run back with the click")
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

    /// A session in one window holds Clean and Miss, whichever window is
    /// in front: a flash card asking in another leaves the press to the
    /// session, whose run it marks. The only check of `MainWindow.mark`'s
    /// glue to who holds the pedal (`PeopleModel.hold`).
    @MainActor
    func testAPedalWithAnotherWindowsCardInFrontMarksOnlyTheSessionsRun() throws {
        // Arrange: a second window in front, its Fretboard deck asking
        let app = twoCleanOfTheChorus()
        app.typeKey("n", modifierFlags: .command)
        let back = app.windows.element(boundBy: 1)
        XCTAssertTrue(back.appears(within: 10), "a second window")
        let front = app.windows.element(boundBy: 0)
        let sidebar = front.outlines["Songs"]
        XCTAssertTrue(sidebar.appears(within: 10), "the new window's sidebar")
        sidebar.staticTexts["Theory and Cards"].click()
        app.chooseDeck("Fretboard")
        XCTAssertTrue(front.buttons["Show Answer"].appears(within: 5), "the card asking")

        // Act: Clean, as a MIDI pedal sends it
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Pedal: Clean"].click()

        // Assert: the session's third clean, and the card still asking
        XCTAssertTrue(barCount(3, in: back).appears(within: 5), "the session's run marked")
        XCTAssertTrue(
            front.buttons["I Knew It"].staysAway(for: 1), "the card kept its question")
    }
}

private extension SessionBarUITests {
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

    /// The steps' panel's text holding `words`: the coach beside the
    /// step's page.
    @MainActor
    func coachSays(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.groups["Steps"].staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)
        ).firstMatch
    }

    /// The steps' panel's text starting with `words`.
    @MainActor
    func coachStarts(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.groups["Steps"].staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", words, words)
        ).firstMatch
    }

    /// The bar's figure of `count` clean in a row, in `window` (the app
    /// itself where it has one window).
    @MainActor
    func barCount(_ count: Int, in window: XCUIElement) -> XCUIElement {
        let pattern = "(?s).*\\b\(count),? clean.*"
        return window.groups["PlayerBar"].descendants(matching: .any).matching(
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
