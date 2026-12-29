import XCTest

/// The tuner the window opens on: left by "I'm in Tune", Skip, your own
/// tuner, or another screen; and whether the plan made after still tunes.
final class LaunchTunerUITests: UITestCase {
    /// The plan's tile for the step titled `title`: "Tune, not timed".
    @MainActor
    private func tile(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "\(title), "))
            .firstMatch
    }

    /// The app opens on the tuner, which passes the audit; Return, for
    /// "I'm in Tune" whatever was heard, plays with the rig on and leaves
    /// tuning out of the plan.
    ///
    /// The only check that "I'm in Tune" plays with the rig on and
    /// records the guitar tuned (`MainWindow.moveLaunchTuner`,
    /// `.toPlay(recordsTheGuitarTuned: true)`);
    /// LaunchTunerScreenTests.inTuneGoesOnToPlayRecordingTheGuitarTuned
    /// and SessionPlanTests.tuningAtLaunchCountsForAnHour pin the
    /// rules.
    @MainActor
    func testTheAppOpensOnTheTunerAndReturnStartsPlayingTuned() throws {
        // Arrange: the A string heard 8 cents sharp
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].appears(within: 10))
        try app.auditAccessibility()
        XCTAssertTrue(app.staticTexts["5th string, A"].appears(within: 10))

        // Act: Return, for "I'm in Tune", whatever was heard
        app.typeKey(.return, modifierFlags: [])

        // Assert: Play, with the rig on
        XCTAssertTrue(app.buttons["Turn Amp Off"].appears(within: 5))

        // Act: a plan from Today
        planningFifteenMinutesFromToday(app)

        // Assert: no Tune step, the rest given its minutes
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].appears(within: 5))
        XCTAssertTrue(tile("Hear it first", in: app).exists)
        XCTAssertFalse(tile("Tune", in: app).exists)
    }

    /// The only check that Skip plays with the rig off and records
    /// nothing (`MainWindow.moveLaunchTuner`, where one test of
    /// `recordsTheGuitarTuned` decides both);
    /// LaunchTunerScreenTests.skipGoesOnToPlayWithoutRecordingTheGuitarTuned
    /// pins the rule.
    @MainActor
    func testEscapeSkipsTheLaunchTunerAndLeavesTuningInThePlan() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].appears(within: 10))

        // Act: Escape, for Skip
        app.typeKey(.escape, modifierFlags: [])

        // Assert: Play, with the rig off
        XCTAssertTrue(app.staticTexts["Tune Up"].disappears(within: 5))
        XCTAssertTrue(app.buttons["Turn Amp On"].exists)

        // Act: a plan from Today
        planningFifteenMinutesFromToday(app)

        // Assert: a Tune step, as the guitar was never said to be in tune
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].appears(within: 5))
        XCTAssertTrue(tile("Tune", in: app).exists)
    }

    /// One of the two checks, with the heard-in-tune test below, that
    /// leaving for a screen records what was heard
    /// (`MainWindow.moveLaunchTuner`, `.forAScreen`, calling
    /// `TunerModel.leftLaunchTuner`);
    /// LaunchTuningTests.leavingAfterAStringHeardOutOfTuneDoesnt pins
    /// the rule.
    @MainActor
    func testStartingASessionLeavesTheLaunchTunerAndASharpStringStillTunes() throws {
        // Arrange: Today, where a session is planned, is under the tuner,
        // which hears the A string 8 cents sharp
        let app = launchOnTheTuner(hearing: .aStringSharp)

        // Act: Start a Session…
        app.groups["PlayerBar"].buttons["Start a Session…"].click()

        // Assert: Today, the tuner left
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["Tune Up"].disappears(within: 5))

        // Act: 15 minutes on Song A
        planningFifteenMinutes(app)

        // Assert: a Tune step, as the string last heard was out of tune
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].appears(within: 5))
        XCTAssertTrue(tile("Tune", in: app).exists)
    }

    /// The tuner the app opens on tunes to the A the person practicing
    /// set, read as it tunes, not as the app began, before any journal
    /// was open to read it from.
    @MainActor
    func testTheTunerAtLaunchTunesToThePersonsRaisedA() throws {
        // Arrange: A raised to 442 Hz in Advanced, over the tuner
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].appears(within: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["Advanced"].appears(within: 10))
        app.toolbars.buttons["Advanced"].click()
        XCTAssertTrue(app.buttons["Raise A"].appears(within: 5))
        app.buttons["Raise A"].click()
        app.buttons["Raise A"].click()
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "quit")

        // Act
        app.relaunch()

        // Assert
        XCTAssertTrue(app.staticTexts["Tune Up"].appears(within: 10))
        XCTAssertTrue(
            app.staticTexts["Tuning to A = 442 Hz, as set in Settings › Advanced"]
                .appears(within: 5))
    }

    /// The setting it turns off is the person practicing's, kept in the
    /// test's own journal, so this never changes the Mac user's.
    @MainActor
    func testYourOwnTunerAtLaunchSaysWhereToTurnTheTunerBackOn() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].appears(within: 10))

        // Act: your own tuner, then Return for OK
        app.buttons["I'll Use My Own Tuner"].click()
        let told = app.staticTexts[
            "To open on the tuner again, turn on “Open on the tuner” in Settings › General."
        ]
        .appears(within: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: told where to turn it back on, then Play with the rig off
        XCTAssertTrue(told, "says where to turn the tuner back on")
        XCTAssertTrue(app.staticTexts["Tune Up"].disappears(within: 5))
        XCTAssertTrue(app.buttons["Turn Amp On"].exists)
    }

    /// With someone else here too, the tuner the app opens on says whose
    /// guitar input and pitch of A it tunes with, and using your own tuner
    /// names whose setting it turns off.
    @MainActor
    func testTheTunerAtLaunchSaysWhoseSettingsItUses() throws {
        // Act: launch, Sam practicing beside the first person
        let app = launchOnTheTuner(hearing: .aStringSharp, people: ["Sam"])

        // Assert: Sam's
        XCTAssertTrue(
            app.staticTexts["Using Sam's guitar input and pitch of A."].appears(within: 5),
            "says whose")

        // Act: your own tuner
        app.buttons["I'll Use My Own Tuner"].click()

        // Assert: the setting turned off is Sam's
        XCTAssertTrue(
            app.staticTexts["PracticeKit will open on Play for Sam."].appears(within: 5),
            "names whose setting it turns off")
    }

    /// The tuner the app opened on and the Tuner window hear through one
    /// input: closing the window leaves the other hearing.
    ///
    /// The only check that the Tuner window's close reaches the input
    /// it shares (`TunerView`, `TunerModel.close`);
    /// TunerListeningTests.aScreenClosingWhileAnotherIsOpenKeepsTheInput
    /// pins the rule.
    @MainActor
    func testClosingTheTunerWindowLeavesTheLaunchTunerHearing() throws {
        // Arrange: the Tuner window opened over the tuner the app opened on
        let app = launchOnTheTuner(hearing: .aStringSharp)
        app.typeKey("t", modifierFlags: [.command, .shift])
        let window = app.windows["Tuner"]
        XCTAssertTrue(window.staticTexts["5th string, A"].appears(within: 10))

        // Act
        window.buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the tuner the app opened on still hears the string, once
        // the window is gone and past the second of quiet after which a
        // tuner clears a string it no longer hears: the input it shared
        // stops as the last screen hearing it closes, or stops feeding it
        XCTAssertTrue(window.disappears(within: 5))
        XCTAssertTrue(app.staticTexts["Tune Up"].exists)
        XCTAssertTrue(app.staticTexts["5th string, A"].stays(for: 2), "the string is still heard")
    }

    /// The app opened on the tuner, hearing the A string as `hearing`
    /// says, and showing what it hears, with `people` added.
    @MainActor
    private func launchOnTheTuner(
        hearing: FixtureLibrary.TunerHears, people: [String] = []
    ) -> XCUIApplication {
        var library = FixtureLibrary(songs: ["Song A"], people: people)
        library.opensOnTuner = true
        library.tunerHears = hearing
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].appears(within: 10))
        XCTAssertTrue(app.staticTexts["5th string, A"].appears(within: 10))
        return app
    }

    /// Today chosen in the sidebar, then 15 minutes on Song A.
    @MainActor
    private func planningFifteenMinutesFromToday(_ app: XCUIApplication) {
        app.outlines["Songs"].staticTexts["Today"].click()
        planningFifteenMinutes(app)
    }

    /// 15 minutes on Song A, on Today.
    @MainActor
    private func planningFifteenMinutes(_ app: XCUIApplication) {
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
    }

    @MainActor
    func testAGuitarTunedAtLaunchIsStillPlannedToTuneForSomeoneElse() throws {
        // Arrange: in tune at launch, as Sam, then Alex chosen
        let app = launchOnTheTuner(hearing: .aStringSharp, people: ["Alex", "Sam"])
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Sam")
        app.typeKey(.return, modifierFlags: [])
        menu.click()
        app.popovers.buttons["Alex"].click()
        waitUntil(menu, reads: "Who's practicing: Alex")

        // Act
        planningFifteenMinutesFromToday(app)

        // Assert: Alex may not play the same guitar. The heading is read
        // by label or value, as macOS gives it either.
        let heading = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Your 15-minute plan", "Your 15-minute plan")
        ).firstMatch
        XCTAssertTrue(heading.appears(within: 5))
        XCTAssertTrue(tile("Tune", in: app).exists)
    }

    /// One of the two checks, with Start a Session's above, that leaving
    /// for a screen records what was heard
    /// (`TunerModel.leftLaunchTuner`);
    /// LaunchTuningTests.leavingAfterAStringHeardInTuneCountsAsTuned
    /// pins the rule.
    @MainActor
    func testAGuitarHeardInTuneAndLeftForTodayIsntPlannedToTuneAgain() throws {
        // Arrange: the string heard in tune, never said so
        let app = launchOnTheTuner(hearing: .aStringInTune)
        XCTAssertTrue(app.staticTexts["In tune"].appears(within: 5))

        // Act: Today, under the tuner, chosen in the sidebar
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: the click is the person's way past the tuner, not lost
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["Tune Up"].disappears(within: 5))

        // Act: 15 minutes on Song A
        planningFifteenMinutes(app)

        // Assert: no Tune step
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].appears(within: 5))
        XCTAssertFalse(tile("Tune", in: app).exists)
    }
}
