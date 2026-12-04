import XCTest

final class ReportsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testSharingAReportAsksWhichDaysAndPassesTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert
        XCTAssertTrue(app.sheets.staticTexts["Share Practice Report"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.radioButtons["This Week"].exists)
        try app.auditAccessibility()
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.menuBars.menuBarItems["File"].exists)
    }

    @MainActor
    func testARecordedTakeCanGoAlongWithTheReport() throws {
        // Arrange: a take of Song A, recorded today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 10))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].waitForExistence(timeout: 5))
        sleep(2)
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(
            app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
                .firstMatch.waitForExistence(timeout: 5))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: the take is offered, on, as the person's own choice
        let include = app.sheets.checkBoxes["Include my recordings (1 take)"]
        XCTAssertTrue(include.waitForExistence(timeout: 5))
        XCTAssertEqual(include.value as? Int, 1)
        app.sheets.buttons["Cancel"].click()
    }

    @MainActor
    func testAReportCanCoverDaysThePersonChooses() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        XCTAssertTrue(app.sheets.radioButtons["Days I Choose"].waitForExistence(timeout: 5))

        // Act
        app.sheets.radioButtons["Days I Choose"].click()

        // Assert: the first and last day to choose
        XCTAssertTrue(app.sheets.datePickers["From"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.datePickers["To"].exists)
        try app.auditAccessibility()
        app.sheets.buttons["Cancel"].click()
    }
}
