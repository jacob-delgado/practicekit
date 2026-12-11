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
    func testAFolderThatCantBeOpenedIsNamedAndTheRestListed() throws {
        // Act: a library with a song, and a folder of songs locked away
        let app = FixtureLibrary(songs: ["Song A"], lockedFolder: "Old Songs").launch()

        // Assert: the song listed, the folder named with where to look
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        let named = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
            "Couldn't open the folder “Old Songs” in your library",
            "Couldn't open the folder “Old Songs” in your library")
        XCTAssertTrue(banner.staticTexts.matching(named).firstMatch.exists)
        XCTAssertTrue(banner.buttons["Show in Finder"].exists)
        XCTAssertTrue(banner.buttons["Try Again"].exists)
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Song A"].exists)
        XCTAssertFalse(app.outlines["Songs"].staticTexts["Locked Song"].exists)
    }

    @MainActor
    func testADamagedFileSetAsideCanBeShownInFinder() throws {
        // Arrange: a song whose sections file is damaged
        let app = FixtureLibrary(songs: ["Song Damaged"]).launch()

        // Act
        app.outlines["Songs"].staticTexts["Song Damaged"].click()

        // Assert: the file kept beside the song can be found
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        XCTAssertTrue(banner.buttons["Show in Finder"].exists)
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
