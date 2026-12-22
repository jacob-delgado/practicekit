import XCTest

final class SongStatusUITests: UITestCase {
    /// Along the way, the only check of File › Song Status, the row's
    /// menu's in the menu bar, as the HIG asks: it sets the status of the
    /// song chosen through `SongStatusModel.set`, as the row's does.
    @MainActor
    func testASongMovesToTheGroupChosenForIt() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.staticTexts["Song A"].appears(within: 10))

        // Act: right-click Song A and choose Working On, the row's item,
        // not File's of the same name
        sidebar.staticTexts["Song A"].rightClick()
        sidebar.menuItems["Working On"].click()

        // Assert: a Working On group now holds it
        XCTAssertTrue(sidebar.staticTexts["Working On"].appears(within: 5))

        // Act: Song B chosen, then File › Song Status › Mastered
        sidebar.staticTexts["Song B"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song B opens")
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["Song Status"].click()
        let fullyLearned = app.menuBars.menuItems["Mastered"]
        XCTAssertTrue(fullyLearned.appears(within: 5), "Song Status opens")
        fullyLearned.click()

        // Assert: a Can Play group now holds it
        XCTAssertTrue(
            sidebar.staticTexts["Can Play"].appears(within: 5), "File › Song Status sets it")
    }

    @MainActor
    func testThePlayerSetsTheStatusAndShowsTimeOnTheSong() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act
        app.radioButtons["Mastered"].click()

        // Assert
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Can Play"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["0 min practiced, 0 min just playing"].exists)
        // And when it got there, as the song's status line says it
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        let reached = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Mastered \(today)", "Mastered \(today)"))
        XCTAssertTrue(reached.firstMatch.appears(within: 5))
    }
}
