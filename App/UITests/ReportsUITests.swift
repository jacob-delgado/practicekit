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
}
