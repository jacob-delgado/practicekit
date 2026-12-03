import XCTest

final class NavigationUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testBackReturnsToTheSongAndForwardToImport() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 10))
        sidebar.staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        sidebar.staticTexts["Import"].click()
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].waitForExistence(timeout: 10))

        // Act: back
        app.typeKey("[", modifierFlags: .command)

        // Assert: the song's player is back
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))

        // Act: forward
        app.toolbars.buttons["Forward"].click()

        // Assert: the Import screen again
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].waitForExistence(timeout: 10))
    }
}
