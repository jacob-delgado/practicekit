import XCTest

final class TunerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openTuner() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.typeKey("t", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.windows["Tuner"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func testTheTunerHearsAnASharpAndSaysToComeUpToTheNote() throws {
        // Act: the test input plays the A string 8 cents sharp
        let app = openTuner()

        // Assert: what to do, in plain words with no cents
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(tuner.staticTexts["A 2"].waitForExistence(timeout: 10))
        XCTAssertTrue(
            tuner.staticTexts["Sharp: loosen below the note, then tune up to it"]
                .waitForExistence(timeout: 5))
        let cents = tuner.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'cents'"))
        XCTAssertEqual(cents.count, 0)
    }

    @MainActor
    func testTheTunerPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openTuner()
        XCTAssertTrue(app.windows["Tuner"].staticTexts["A 2"].waitForExistence(timeout: 10))

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testASessionsTuneStepCanUseYourOwnTuner() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["10 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["I'll Use My Own Tuner"].waitForExistence(timeout: 10))

        // Act
        app.buttons["I'll Use My Own Tuner"].click()

        // Assert: on to the next step
        XCTAssertTrue(app.staticTexts["Hear it first"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.buttons["Stop Playing"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.buttons["Start Playing"].exists)
    }
}
