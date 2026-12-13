import XCTest

/// People added, in the person menu and in Settings.
final class PeopleUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAddingAPersonSwitchesToThem() throws {
        // Arrange
        let app = openAddPerson()
        app.sheets.textFields.firstMatch.click()
        app.typeText("Sam")

        // Act
        app.buttons["Add"].click()

        // Assert
        let switched = NSPredicate(format: "label == %@", "Who's practicing: Sam")
        expectation(for: switched, evaluatedWith: personMenu(in: app))
        waitForExpectations(timeout: 10)
    }

    @MainActor
    func testTheAddPersonSheetPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openAddPerson()

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testAPersonAddedInSettingsIsInAnOpenWindowsMenu() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(personMenu(in: app).waitForExistence(timeout: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].waitForExistence(timeout: 10))
        app.toolbars.buttons["People"].click()

        // Act: Alex, then Sam, added in Settings
        for name in ["Alex", "Sam"] {
            app.buttons["Add Person…"].click()
            XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 5))
            app.sheets.textFields.firstMatch.click()
            app.typeText(name)
            app.sheets.buttons["Add"].click()
            XCTAssertTrue(app.sheets.firstMatch.waitForNonExistence(timeout: 5))
        }
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the window's menu has both, Sam practicing
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Sam")
        menu.click()
        XCTAssertTrue(app.popovers.buttons["Alex"].waitForExistence(timeout: 5))
    }
}
