import XCTest

/// The tuner the window opens on: left by "I'm in Tune", Skip, your own
/// tuner, or another screen; and whether the plan made after still tunes.
final class LaunchTunerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The plan's tile for the step titled `title`: "Tune, 2 minutes".
    @MainActor
    private func tile(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "\(title), "))
            .firstMatch
    }

    @MainActor
    func testTheAppOpensOnTheTunerAndReturnStartsPlaying() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].waitForExistence(timeout: 10))
        try app.auditAccessibility()

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert: Play, with the rig on
        XCTAssertTrue(app.buttons["Turn Amp Off"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testEscapeSkipsTheLaunchTuner() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].waitForExistence(timeout: 10))

        // Act
        app.typeKey(.escape, modifierFlags: [])

        // Assert: Play, with the rig off
        XCTAssertFalse(app.staticTexts["Tune Up"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Turn Amp On"].exists)
    }

    @MainActor
    func testChoosingTodayInTheSidebarLeavesTheLaunchTuner() throws {
        // Arrange: Today is the screen the window shows without the tuner
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].waitForExistence(timeout: 10))

        // Act
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: the click is the person's way past the tuner, not lost
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Tune Up"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testStartingASessionLeavesTheLaunchTuner() throws {
        // Arrange: Today, where a session is planned, is under the tuner
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].waitForExistence(timeout: 10))

        // Act
        app.groups["PlayerBar"].buttons["Start a Session…"].click()

        // Assert
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Tune Up"].waitForNonExistence(timeout: 5))
    }

    /// The setting it turns off is kept apart from the person's under UI
    /// test (`AppSettings.store`), so this never changes theirs.
    @MainActor
    func testYourOwnTunerAtLaunchSaysWhereToTurnTheTunerBackOn() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].waitForExistence(timeout: 10))

        // Act: your own tuner, then Return for OK
        app.buttons["I'll Use My Own Tuner"].click()
        let told = app.staticTexts[
            "To open on the tuner again, turn on “Open on the tuner” in Settings › General."
        ]
        .waitForExistence(timeout: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: told where to turn it back on, then Play with the rig off
        XCTAssertTrue(told, "says where to turn the tuner back on")
        XCTAssertFalse(app.staticTexts["Tune Up"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Turn Amp On"].exists)
    }

    /// The tuner the app opened on and the Tuner window hear through one
    /// input: closing the window leaves the other hearing.
    @MainActor
    func testClosingTheTunerWindowLeavesTheLaunchTunerHearing() throws {
        // Arrange: the Tuner window opened over the tuner the app opened on
        let app = launchOnTheTuner(hearingInTune: false)
        app.typeKey("t", modifierFlags: [.command, .shift])
        let window = app.windows["Tuner"]
        XCTAssertTrue(window.staticTexts["5th string, A"].waitForExistence(timeout: 10))

        // Act
        window.buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the tuner the app opened on still hears the string
        XCTAssertTrue(window.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Tune Up"].exists)
        XCTAssertFalse(
            app.staticTexts["5th string, A"].waitForNonExistence(timeout: 3),
            "the string is still heard")
    }

    /// The app opened on the tuner, left by `key`: Return for in tune,
    /// Escape to skip; then 15 minutes on Song A from Today.
    @MainActor
    private func planningAfterTheLaunchTuner(leftBy key: XCUIKeyboardKey) -> XCUIApplication {
        let app = launchOnTheTuner(hearingInTune: false)
        app.typeKey(key, modifierFlags: [])
        return planningFifteenMinutesFromToday(app)
    }

    /// The app opened on the tuner, hearing the A string in tune or 8
    /// cents sharp, and showing what it hears.
    @MainActor
    private func launchOnTheTuner(hearingInTune: Bool) -> XCUIApplication {
        var library = FixtureLibrary(songs: ["Song A"])
        library.opensOnTuner = true
        library.tunerHearsInTune = hearingInTune
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Tune Up"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["5th string, A"].waitForExistence(timeout: 10))
        return app
    }

    /// Today chosen in the sidebar, then 15 minutes on Song A.
    @MainActor
    private func planningFifteenMinutesFromToday(_ app: XCUIApplication) -> XCUIApplication {
        app.outlines["Songs"].staticTexts["Today"].click()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        return app
    }

    @MainActor
    func testAGuitarTunedAtLaunchIsntPlannedToTuneAgain() throws {
        // Act: in tune at launch, then a plan
        let app = planningAfterTheLaunchTuner(leftBy: .return)

        // Assert: no Tune step, the rest given its minutes
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].waitForExistence(timeout: 5))
        XCTAssertTrue(tile("Hear it first", in: app).exists)
        XCTAssertFalse(tile("Tune", in: app).exists)
    }

    @MainActor
    func testAGuitarTunedAtLaunchIsStillPlannedToTuneForSomeoneElse() throws {
        // Arrange: in tune at launch, then Alex added and chosen
        let app = launchOnTheTuner(hearingInTune: false)
        app.typeKey(.return, modifierFlags: [])
        addPerson("Alex", in: app)

        // Act
        _ = planningFifteenMinutesFromToday(app)

        // Assert: Alex may not play the same guitar. The heading is read
        // by label or value, as macOS gives it either.
        let heading = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Your 15-minute plan", "Your 15-minute plan")
        ).firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertTrue(tile("Tune", in: app).exists)
    }

    @MainActor
    func testAGuitarHeardInTuneAndLeftForTodayIsntPlannedToTuneAgain() throws {
        // Arrange: the string heard in tune, never said so
        let app = launchOnTheTuner(hearingInTune: true)
        XCTAssertTrue(app.staticTexts["In tune"].waitForExistence(timeout: 5))

        // Act: Today, under the tuner, chosen in the sidebar
        _ = planningFifteenMinutesFromToday(app)

        // Assert
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].waitForExistence(timeout: 5))
        XCTAssertFalse(tile("Tune", in: app).exists)
    }

    @MainActor
    func testAGuitarHeardOutOfTuneAndLeftForTodayStillPlansToTune() throws {
        // Arrange: the string heard sharp
        let app = launchOnTheTuner(hearingInTune: false)

        // Act
        _ = planningFifteenMinutesFromToday(app)

        // Assert
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].waitForExistence(timeout: 5))
        XCTAssertTrue(tile("Tune", in: app).exists)
    }

    @MainActor
    func testSkippingTheLaunchTunerStillPlansToTune() throws {
        // Act: the launch tuner skipped, then a plan
        let app = planningAfterTheLaunchTuner(leftBy: .escape)

        // Assert
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].waitForExistence(timeout: 5))
        XCTAssertTrue(tile("Tune", in: app).exists)
    }
}
