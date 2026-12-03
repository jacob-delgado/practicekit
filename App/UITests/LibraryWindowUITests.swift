import XCTest

final class LibraryWindowUITests: XCTestCase {
    private var library: FixtureLibrary?

    override func setUp() {
        continueAfterFailure = false
        library = FixtureLibrary(songs: [])
    }

    @MainActor
    func testWithNoSongsTodayAsksForAnImport() throws {
        // Act
        let app = try XCTUnwrap(library).launch()

        // Assert
        XCTAssertTrue(
            app.buttons["Song to work on today: import a song to practice with"].waitForExistence(
                timeout: 10))
    }

    @MainActor
    func testMainWindowPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = try XCTUnwrap(library).launch()
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 10))

        // Act & Assert
        try app.auditAccessibility()
    }
}
