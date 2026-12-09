import XCTest

final class LibraryWindowUITests: XCTestCase {
    private var library: FixtureLibrary?

    override func setUp() {
        continueAfterFailure = false
        library = FixtureLibrary(songs: [])
    }

    @MainActor
    func testWithNoSongsTodayOffersAnImport() throws {
        // Act
        let app = try XCTUnwrap(library).launch()

        // Assert: a way forward, not a song row that can't be chosen
        let song = app.groups["Song to work on today"]
        XCTAssertTrue(song.waitForExistence(timeout: 10))
        XCTAssertTrue(
            song.staticTexts["Import a song to practice with it. The drills below don't need one."]
                .exists)
        XCTAssertTrue(song.buttons["Import Songs…"].isEnabled)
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
