import XCTest

/// A session belongs to the window: its clock, menu, Focus and summary work
/// on every screen, not only while its own screen shows.
final class SessionFlowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Starts a five-minute session (with Song A when `song`), with planned
    /// minutes `minute` seconds long.
    @MainActor
    private func startSession(song: Bool = false, minute: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        if let minute { app.launchEnvironment["PRACTICEKIT_UI_TEST_MINUTE"] = minute }
        _ = FixtureLibrary(songs: ["Song A"]).launch(app)
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        if song {
            app.buttons["Song to work on today: none chosen"].click()
            app.sheets.staticTexts["Song A"].click()
            app.sheets.buttons["Done"].click()
        }
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Pause Session"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func goToPlay(_ app: XCUIApplication) {
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Drive pedal"].waitForExistence(timeout: 5))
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
        let focused = app.toolbars.buttons["Leave Focus"].waitForExistence(timeout: 5)
        app.typeKey("[", modifierFlags: .command)

        // Assert: Focus took the window to the session; Back left both
        XCTAssertTrue(focused)
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Focus"].waitForExistence(timeout: 5))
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
        // Arrange: ten minutes, on to the warm-up (tune, hear it, warm-up)
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.descendants(matching: .any)["10 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].waitForExistence(timeout: 10))
        app.typeKey(.rightArrow, modifierFlags: .command)
        app.typeKey(.rightArrow, modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Warm-up"].waitForExistence(timeout: 5))

        // Act: stop, confirm, skip the rating
        app.stopSession()
        let said = app.descendants(matching: .any).matching(
            NSPredicate(format: "value CONTAINS 'Stopped after' OR label CONTAINS 'Stopped after'")
        )
        .firstMatch.waitForExistence(timeout: 5)
        app.typeKey(.escape, modifierFlags: [])

        // Assert: back on Today, and today counts as practiced
        XCTAssertTrue(said)
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Start a Session…"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 of 5 practice days"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testASessionStartedFromPlayGoesBackToPlay() throws {
        // Arrange: from Play, to Today through the bar
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        goToPlay(app)
        app.groups["PlayerBar"].buttons["Start a Session…"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Act
        app.stopSession()
        app.sheets.buttons["Skip"].click()

        // Assert
        XCTAssertTrue(app.buttons["Drive pedal"].waitForExistence(timeout: 5))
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
}
