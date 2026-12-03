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
}
