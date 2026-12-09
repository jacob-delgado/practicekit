import XCTest

/// The notes heard in a part, under the waveform.
final class NotesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openNotes() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: [.command, .control])
        let roll = app.descendants(matching: .any)["Chart: Notes"]
        XCTAssertTrue(roll.waitForExistence(timeout: 15))
        return app
    }

    @MainActor
    func testShowNotesGivesARollForEachPartAndPassesTheAudit() throws {
        // Arrange
        let app = openNotes()

        // Act
        app.radioButtons["Bass"].click()

        // Assert
        XCTAssertTrue(app.descendants(matching: .any)["Chart: Notes"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Notes now"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testClickingTheRollMovesThePlayPosition() throws {
        // Arrange
        let app = openNotes()
        let roll = app.descendants(matching: .any)["Chart: Notes"]

        // Act: three quarters of the way along a four-second song
        roll.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).click()

        // Assert
        XCTAssertTrue(app.staticTexts["0:03"].waitForExistence(timeout: 5))
    }
}
