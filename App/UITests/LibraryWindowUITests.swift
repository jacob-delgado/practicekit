import XCTest

final class LibraryWindowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testEmptyLibraryTellsTheUserWhereSongsAppear() {
        // Arrange
        let app = XCUIApplication()

        // Act
        app.launch()

        // Assert
        XCTAssertTrue(app.staticTexts["No Songs Yet"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testMainWindowPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = XCUIApplication()
        app.launch()

        // Act & Assert
        try app.auditAccessibility()
    }
}
