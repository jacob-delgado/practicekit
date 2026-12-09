import XCTest

/// Today's song to work on: chosen from a picker of songs and their
/// sections, with no dead end on the way.
final class TodayUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testThePickersDoneWaitsForASongOrSection() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let song = app.buttons["Song to work on today: none chosen"]
        XCTAssertTrue(song.waitForExistence(timeout: 10))

        // Act: open the picker
        song.click()

        // Assert: a song or a verse, chorus and the like, nothing chosen
        // yet, so Done waits
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Choose a Song or a Section"].waitForExistence(timeout: 5))
        XCTAssertFalse(sheet.buttons["Done"].isEnabled)

        // Act: choose Song A
        sheet.staticTexts["Song A"].click()

        // Assert
        XCTAssertTrue(sheet.buttons["Done"].isEnabled)
        try app.auditAccessibility()
    }

    @MainActor
    func testADoubleClickInThePickerChoosesTheSong() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let song = app.buttons["Song to work on today: none chosen"]
        XCTAssertTrue(song.waitForExistence(timeout: 10))
        song.click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Song A"].waitForExistence(timeout: 5))

        // Act
        sheet.staticTexts["Song A"].doubleClick()

        // Assert: chosen, and the picker closed
        XCTAssertTrue(app.buttons["Song to work on today: Song A"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }
}
