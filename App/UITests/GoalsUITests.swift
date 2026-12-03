import XCTest

/// Today's goals: added, checked off and removed, and counted in the
/// session's summary.
final class GoalsUITests: XCTestCase {
    @MainActor
    private func launchToday() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    private func choose(_ length: String, in app: XCUIApplication) {
        app.descendants(matching: .any)[length].firstMatch.click()
    }

    @MainActor
    func testAGoalIsAddedCheckedOffAndRemoved() throws {
        // Arrange
        let app = launchToday()
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.textFields.firstMatch.waitForExistence(timeout: 5))
        app.popovers.textFields.firstMatch.click()
        app.typeText("Verse at 80 BPM")

        // Act: add, check off, remove
        app.popovers.buttons["Add"].click()
        let goal = app.checkBoxes["Verse at 80 BPM"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        goal.click()
        let checked = (goal.value as? Int) == 1
        app.buttons["Remove Verse at 80 BPM"].click()

        // Assert
        XCTAssertTrue(checked)
        XCTAssertFalse(app.checkBoxes["Verse at 80 BPM"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testTheSummarySaysHowManyOfTodaysGoalsWereMet() throws {
        // Arrange: two goals, one checked off
        let app = launchToday()
        for text in ["Verse at 80 BPM", "Chorus clean"] {
            app.buttons["Add a Goal…"].click()
            XCTAssertTrue(app.popovers.textFields.firstMatch.waitForExistence(timeout: 5))
            app.popovers.textFields.firstMatch.click()
            app.typeText(text)
            app.popovers.buttons["Add"].click()
            XCTAssertTrue(app.checkBoxes[text].waitForExistence(timeout: 5))
        }
        app.checkBoxes["Chorus clean"].click()
        choose("5 min", in: app)
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Finish"].waitForExistence(timeout: 10))

        // Act
        app.buttons["Finish"].click()

        // Assert
        XCTAssertTrue(app.sheets.staticTexts["Goals met"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.staticTexts["1 of 2"].exists)
    }

    @MainActor
    func testTheSuggestedGoalIsAddedWithOneClick() throws {
        // Arrange: no goals yet, so PracticeKit suggests one
        let app = launchToday()
        let add = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Add the suggested goal: '")
        ).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        let suggestion = String(add.label.dropFirst("Add the suggested goal: ".count))

        // Act
        add.click()

        // Assert: it is today's goal, marked as suggested
        XCTAssertTrue(app.checkBoxes[suggestion].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["suggested by PracticeKit"].exists)
    }
}
