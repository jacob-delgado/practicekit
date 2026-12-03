import XCTest

final class SongStatusUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testASongMovesToTheGroupChosenForIt() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.staticTexts["Song A"].waitForExistence(timeout: 10))

        // Act: right-click Song A and choose Working On
        sidebar.staticTexts["Song A"].rightClick()
        app.menuItems["Working On"].click()

        // Assert: a Working On group now holds it
        XCTAssertTrue(sidebar.staticTexts["Working On"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testThePlayerSetsTheStatusAndShowsTimeOnTheSong() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))

        // Act
        app.radioButtons["Mastered"].click()

        // Assert
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Can Play"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["0 min practiced, 0 min just playing"].exists)
        // And when it got there, as the song's status line says it
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        let reached = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Mastered \(today)", "Mastered \(today)"))
        XCTAssertTrue(reached.firstMatch.waitForExistence(timeout: 5))
    }
}
