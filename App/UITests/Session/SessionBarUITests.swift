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
