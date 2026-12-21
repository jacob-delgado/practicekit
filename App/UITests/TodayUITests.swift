import XCTest

/// Today's song to work on: chosen from a picker of songs and their
/// sections, with no dead end on the way.
final class TodayUITests: UITestCase {
    @MainActor
    func testThePickersDoneWaitsForASongOrSection() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let song = app.buttons["Song to work on today: none chosen"]
        XCTAssertTrue(song.appears(within: 10))

        // Act: open the picker
        song.click()

        // Assert: a song or a verse, chorus and the like, nothing chosen
        // yet, so Done waits
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Choose a Song or a Section"].appears(within: 5))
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
        XCTAssertTrue(song.appears(within: 10))
        song.click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Song A"].appears(within: 5))

        // Act
        sheet.staticTexts["Song A"].doubleClick()

        // Assert: chosen, and the picker closed
        XCTAssertTrue(app.buttons["Song to work on today: Song A"].appears(within: 5))
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }

    /// A part chosen and then removed in the player leaves the song chosen
    /// whole, so the plan never names a part the song no longer has.
    @MainActor
    func testAPartRemovedInThePlayerLeavesTheWholeSongChosen() throws {
        // Arrange: the chorus chosen
        let app = FixtureLibrary(songs: ["Song Parts"]).launch()
        app.buttons["Song to work on today: none chosen"].click()
        let chorus = app.sheets.staticTexts["Song Parts, Chorus"]
        XCTAssertTrue(chorus.appears(within: 5))
        chorus.click()
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(app.buttons["Song to work on today: Song Parts, Chorus"].appears(within: 5))

        // Act: the chorus removed in the player, then back to Today
        app.outlines["Songs"].staticTexts["Song Parts"].click()
        let section = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chorus, '"))
            .firstMatch
        XCTAssertTrue(section.appears(within: 10))
        section.rightClick()
        app.windows.firstMatch.menus.firstMatch.menuItems["Remove Section"].click()
        XCTAssertTrue(section.disappears(within: 5))
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert
        XCTAssertTrue(app.buttons["Song to work on today: Song Parts"].appears(within: 5))
        XCTAssertFalse(app.staticTexts["Part: Chorus"].exists)
    }
}
