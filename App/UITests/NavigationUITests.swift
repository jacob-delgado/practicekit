import XCTest

final class NavigationUITests: UITestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testBackReturnsToTheSongAndForwardToImport() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.appears(within: 10))
        sidebar.staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        sidebar.staticTexts["Import"].click()
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].appears(within: 10))

        // Act: back
        app.typeKey("[", modifierFlags: .command)

        // Assert: the song's player is back
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act: forward
        app.toolbars.buttons["Forward"].click()

        // Assert: the Import screen again
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].appears(within: 10))
    }
}
