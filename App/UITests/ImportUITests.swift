import XCTest

final class ImportUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAQueuedSongIsImportedIntoTheLibrary() throws {
        // Act
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()

        // Assert
        let queue = app.descendants(matching: .any)["Import Queue"]
        XCTAssertTrue(queue.waitForExistence(timeout: 10))
        XCTAssertTrue(queue.staticTexts["Imported"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.outlines["Songs"].staticTexts["New Song"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testAnImportedSongOpensInThePlayer() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let song = app.outlines["Songs"].staticTexts["New Song"]
        let clickable = expectation(
            for: NSPredicate(format: "isHittable == true"), evaluatedWith: song)
        wait(for: [clickable], timeout: 30)

        // Act
        song.click()

        // Assert
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testTheImportScreenPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], imports: ["New Song"]).launch()
        let queue = app.descendants(matching: .any)["Import Queue"]
        XCTAssertTrue(queue.staticTexts["Imported"].waitForExistence(timeout: 30))

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testTheEmptyImportScreenSaysWhatToDo() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act
        app.outlines["Songs"].staticTexts["Import"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Choose Songs…"].exists)
    }
}
