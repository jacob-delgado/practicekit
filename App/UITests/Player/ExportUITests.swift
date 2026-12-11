import XCTest

final class ExportUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openExportSheet(songs: [String] = ["Song A"]) -> XCUIApplication {
        let app = FixtureLibrary(songs: songs).launch()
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
    func testTheSheetSaysHowManyFilesItMakesAndWhere() throws {
        // Arrange
        let app = openExportSheet()
        let said = { (start: String) in
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
            ).firstMatch
        }
        XCTAssertTrue(
            said("Makes 12 files of Song A: practice mixes").waitForExistence(timeout: 10))

        // Act
        app.checkBoxes["Also make copies at 75% speed"].click()

        // Assert: counted again, with where they go
        let counted = said("Makes 8 files of Song A: practice mixes")
        XCTAssertTrue(counted.waitForExistence(timeout: 10))
        let text = (counted.value as? String) ?? counted.label
        XCTAssertTrue(text.hasSuffix("They go in “mixes” in the song's folder in your library."))
    }

    @MainActor
    func testWithNoSongChosenThisSongIsDimmed() throws {
        // Arrange: on Today, no song chosen
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 10))

        // Act
        app.typeKey("e", modifierFlags: .command)

        // Assert
        XCTAssertTrue(app.staticTexts["Export Practice Mixes"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.radioButtons["This song"].isEnabled)
        XCTAssertEqual(app.radioButtons["All songs"].value as? Int, 1)
    }

    @MainActor
    func testStoppingAnExportSaysItWasStopped() throws {
        // Arrange: eight songs, so it's surely still going when Stop is
        // clicked
        let app = openExportSheet(songs: "ABCDEFGH".map { "Song \($0)" })
        app.radioButtons["All songs"].click()
        app.buttons["Export"].click()
        let stop = app.buttons["Stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))

        // Act
        stop.click()

        // Assert: stopped, not "every mix was already there"
        let stopped = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Stopped ' OR value BEGINSWITH 'Stopped '"))
        XCTAssertTrue(stopped.firstMatch.waitForExistence(timeout: 60))
        XCTAssertFalse(app.staticTexts["Every mix was already there."].exists)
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
