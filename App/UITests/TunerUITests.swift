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
        XCTAssertTrue(tuner.staticTexts["5th string, A"].waitForExistence(timeout: 10))
        XCTAssertTrue(
            tuner.staticTexts["Sharp: loosen it a little below A, then tighten up to it"]
                .waitForExistence(timeout: 5))
        let cents = tuner.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'cents' OR value CONTAINS[c] 'cents'"))
        XCTAssertEqual(cents.count, 0)
    }

    @MainActor
    func testATuningIsChosenFromTheList() throws {
        // Arrange
        let app = openTuner()
        let tuner = app.windows["Tuner"]
        let tuning = tuner.buttons["Tuning: Standard"]
        XCTAssertTrue(tuning.waitForExistence(timeout: 5))

        // Act: open the list, and choose E♭ standard
        tuning.click()
        let eFlat = app.popovers.radioButtons["E♭ standard (half step down)"]
        let listed = eFlat.waitForExistence(timeout: 5)
        eFlat.click()

        // Assert: one click chose it from the ten and closed the list, its
        // strings in flats
        XCTAssertTrue(listed, "the tunings are listed")
        XCTAssertTrue(
            tuner.buttons["Tuning: E♭ standard (half step down)"].waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: eFlat)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(tuner.buttons["2nd string, B♭"].exists)
        XCTAssertTrue(tuner.buttons["1st string, high E♭"].exists)
    }

    @MainActor
    func testEachStringHasANameOfItsOwnWhereTwoShareANote() throws {
        // Arrange
        let app = openTuner()
        let tuner = app.windows["Tuner"]
        let tuning = tuner.buttons["Tuning: Standard"]
        XCTAssertTrue(tuning.waitForExistence(timeout: 5))

        // Act: Drop D, whose 6th and 4th strings are both D
        tuning.click()
        let dropD = app.popovers.radioButtons["Drop D"]
        XCTAssertTrue(dropD.waitForExistence(timeout: 5))
        dropD.click()

        // Assert: each D said apart by its string
        XCTAssertTrue(tuner.buttons["Tuning: Drop D"].waitForExistence(timeout: 5))
        XCTAssertTrue(tuner.buttons["6th string, D"].exists)
        XCTAssertTrue(tuner.buttons["4th string, D"].exists)
        XCTAssertTrue(tuner.buttons["1st string, high E"].exists)
    }

    @MainActor
    func testAStringChosenIsTunedUntilAuto() throws {
        // Arrange: the test input plays the A string
        let app = openTuner()
        let tuner = app.windows["Tuner"]
        let auto = tuner.buttons["Auto"]
        XCTAssertTrue(auto.waitForExistence(timeout: 5))
        XCTAssertTrue(auto.isSelected, "Auto is chosen at first")

        // Act: choose the low E string
        tuner.buttons["6th string, E"].click()

        // Assert: chosen, and the A heard is measured from E
        XCTAssertTrue(tuner.buttons["6th string, E"].isSelected)
        XCTAssertFalse(auto.isSelected)
        XCTAssertTrue(
            tuner.staticTexts["This is A: loosen it down to E"].waitForExistence(timeout: 5))

        // Act: back to Auto
        auto.click()

        // Assert: the A string found again
        XCTAssertTrue(auto.isSelected)
        XCTAssertFalse(tuner.buttons["6th string, E"].isSelected)
        XCTAssertTrue(
            tuner.staticTexts["Sharp: loosen it a little below A, then tighten up to it"]
                .waitForExistence(timeout: 5))
    }

    @MainActor
    func testChoosingATuningGoesBackToAuto() throws {
        // Arrange: the low E string chosen
        let app = openTuner()
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(tuner.buttons["6th string, E"].waitForExistence(timeout: 5))
        tuner.buttons["6th string, E"].click()

        // Act: choose Drop D
        tuner.buttons["Tuning: Standard"].click()
        let dropD = app.popovers.radioButtons["Drop D"]
        XCTAssertTrue(dropD.waitForExistence(timeout: 5))
        dropD.click()

        // Assert
        XCTAssertTrue(tuner.buttons["Tuning: Drop D"].waitForExistence(timeout: 5))
        XCTAssertTrue(tuner.buttons["Auto"].isSelected)
    }

    @MainActor
    func testTheTunerPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openTuner()
        XCTAssertTrue(
            app.windows["Tuner"].staticTexts["5th string, A"].waitForExistence(timeout: 10))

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
}
