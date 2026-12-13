import XCTest

final class BackupUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTheFileMenuOffersBackUpAndRestore() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()

        // Assert
        XCTAssertTrue(app.menuItems["Back Up Library…"].appears(within: 5))
        XCTAssertTrue(app.menuItems["Restore from Backup…"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }
}
