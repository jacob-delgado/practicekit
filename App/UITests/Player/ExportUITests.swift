import XCTest

final class ExportUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openExportSheet() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Export Practice Mixes"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func testExportingASongMakesItsPracticeMixes() throws {
        // Arrange
        let app = openExportSheet()
        app.checkBoxes["Also make copies at 75% speed"].click()

        // Act
        app.buttons["Export"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Made 8 files."].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["Show in Finder"].exists)
    }

    @MainActor
    func testTheExportSheetPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openExportSheet()

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testExportingAsMP3MakesMP3s() throws {
        // Arrange: MP3 is offered only when the app's own LAME is found
        let app = openExportSheet()
        let mp3 = app.radioButtons["MP3"]
        XCTAssertTrue(mp3.waitForExistence(timeout: 5), "the embedded LAME was found")
        mp3.click()

        // Act
        app.buttons["Export"].click()

        // Assert
        let made = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Made ' OR value BEGINSWITH 'Made '"))
        XCTAssertTrue(made.firstMatch.waitForExistence(timeout: 60))
    }
}
