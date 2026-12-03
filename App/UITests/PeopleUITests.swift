import XCTest

final class PeopleUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func personMenu(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing")).firstMatch
    }

    @MainActor
    private func openAddPerson() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let menu = personMenu(in: app)
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        XCTAssertTrue(app.sheets.staticTexts["Add a Person"].waitForExistence(timeout: 10))
        return app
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
}
