import XCTest

final class PlayUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testThePedalboardTurnsPedalsOnAndPassesTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        let drive = app.buttons["Drive pedal"]
        XCTAssertTrue(drive.waitForExistence(timeout: 5))

        // Act
        drive.click()

        // Assert
        XCTAssertEqual(drive.value as? String, "On")
        XCTAssertTrue(app.sliders["Gain"].exists, "each knob is a slider to VoiceOver")
        try app.auditAccessibility()
    }

    @MainActor
    func testADrumGroovePlaysAlongAndStopsWhenTheChoiceChanges() throws {
        // Arrange: the smallest window, where the controls must still fit
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        let groove = app.radioButtons["Drum Groove"]
        XCTAssertTrue(groove.waitForExistence(timeout: 5))
        groove.click()

        // Act
        app.buttons["Start Drum Groove"].click()

        // Assert: playing, then stopped by choosing something else
        let stop = app.buttons["Stop Drum Groove"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertTrue(app.windows.firstMatch.frame.contains(stop.frame))
        try app.auditAccessibility()
        app.radioButtons["Drone"].click()
        let drone = app.buttons["Start Drone"]
        XCTAssertTrue(drone.waitForExistence(timeout: 5))
        XCTAssertTrue(app.windows.firstMatch.frame.contains(drone.frame))
        try app.auditAccessibility()
    }

    @MainActor
    func testFreePlayIsPlayingUntilCountedAsPractice() throws {
        // Arrange: play for a couple of seconds
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        app.buttons["Start Playing"].click()
        sleep(2)
        app.buttons["Stop Playing"].click()
        let count = app.buttons["Count This as Practice"]
        XCTAssertTrue(count.waitForExistence(timeout: 5))

        // Act
        count.click()

        // Assert
        XCTAssertTrue(app.staticTexts["Counted as practice."].waitForExistence(timeout: 5))
        XCTAssertFalse(count.exists)
    }

    @MainActor
    func testAfterPlayingStartTodaysSessionGoesToToday() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        app.buttons["Start Playing"].click()
        sleep(2)
        app.buttons["Stop Playing"].click()
        let start = app.buttons["Start Today's Session"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))

        // Act
        start.click()

        // Assert
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheRigMenuChoosesAndStepsThroughRigs() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.radioButtons["A: Clean"].waitForExistence(timeout: 5))

        // Act: Rig C, then Next Rig twice, wrapping from D to A
        app.typeKey("3", modifierFlags: [.command, .option])
        let chose = app.radioButtons["C: Lead"].value as? Int
        app.typeKey("]", modifierFlags: [.command, .option])
        app.typeKey("]", modifierFlags: [.command, .option])

        // Assert
        XCTAssertEqual(chose, 1)
        XCTAssertEqual(app.radioButtons["A: Clean"].value as? Int, 1)
        XCTAssertTrue(app.menuBars.menuBarItems["Rig"].exists)
    }

    @MainActor
    func testTheRigStaysOnAcrossScreensUntilStoppedFromTheBar() throws {
        // Arrange: the rig on, then another screen
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        app.buttons["Start Playing"].click()
        app.outlines["Songs"].staticTexts["Today"].click()
        let stop = app.groups["PlayerBar"].buttons["Stop Rig"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "the bar shows the rig is still on")
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Rig A: Clean"].exists)

        // Act
        stop.click()

        // Assert: off, and Play says what was played
        XCTAssertFalse(stop.exists)
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Start Playing"].waitForExistence(timeout: 5))
    }
}
