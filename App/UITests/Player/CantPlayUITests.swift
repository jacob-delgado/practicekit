import XCTest

/// A song that can't load or reach the speakers, or what plays along on
/// Play that can't, says why and offers a way on.
final class CantPlayUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testASongWhoseTracksWereDeletedOffersToImportItAgain() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], songsWithoutStems: ["Song C"]).launch()
        let song = app.outlines["Songs"].staticTexts["Song C"]
        XCTAssertTrue(song.waitForExistence(timeout: 10))

        // Act
        song.click()

        // Assert: and offers to import it again, with no mixer for it
        XCTAssertTrue(app.staticTexts["Can't Play This Song"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Import Again…"].exists)
        XCTAssertFalse(app.buttons["Show Mixer"].exists)
    }

    @MainActor
    func testASongThatCantPlayOffersToImportItAgainFromItsRow() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], songsWithoutStems: ["Song C"]).launch()
        let song = app.outlines["Songs"].staticTexts["Song C"]
        XCTAssertTrue(song.waitForExistence(timeout: 10))

        // Act
        song.rightClick()

        // Assert: the way on its screen offers, from the sidebar too
        XCTAssertTrue(app.menuItems["Import Again…"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testASongWhoseTracksCantBeReadOffersAWayOn() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Unreadable"]).launch()
        let song = app.outlines["Songs"].staticTexts["Song Unreadable"]
        XCTAssertTrue(song.waitForExistence(timeout: 10))

        // Act
        song.click()

        // Assert: where the files are, and importing it again, with no
        // mixer: the player was made for it, and its load failed
        XCTAssertTrue(app.staticTexts["Can't Play This Song"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Show in Finder"].exists)
        XCTAssertTrue(app.buttons["Import Again…"].exists)
        XCTAssertFalse(app.buttons["Show Mixer"].exists)
    }

    @MainActor
    func testTracksThatDontLineUpAreNotBlamedOnTheSpeakers() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Mismatched"]).launch()
        let song = app.outlines["Songs"].staticTexts["Song Mismatched"]
        XCTAssertTrue(song.waitForExistence(timeout: 10))

        // Act
        song.click()

        // Assert: the files, and importing it again; not Sound settings
        XCTAssertTrue(app.staticTexts["Can't Play This Song"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Show in Finder"].exists)
        XCTAssertTrue(app.buttons["Import Again…"].exists)
        XCTAssertFalse(app.buttons["Open Sound Settings…"].exists)
    }

    @MainActor
    func testASongThatCantReachTheSpeakersSendsYouToSoundSettings() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.soundUnavailable = true
        let app = library.launch()
        let song = app.outlines["Songs"].staticTexts["Song A"]
        XCTAssertTrue(song.waitForExistence(timeout: 10))

        // Act
        song.click()

        // Assert: Sound settings and Try Again, not a new import
        XCTAssertTrue(app.staticTexts["Can't Play This Song"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Open Sound Settings…"].exists)
        XCTAssertTrue(app.buttons["Try Again"].exists)
        XCTAssertFalse(app.buttons["Import Again…"].exists)
    }

    @MainActor
    func testAPlayAlongThatCouldNotStartIsNoLongerSaidOnceAnotherIsChosen() throws {
        // Arrange: a groove that couldn't reach the speakers, saying so
        var library = FixtureLibrary(songs: ["Song A"], screen: "800x600")
        library.soundUnavailable = true
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        let groove = app.radioButtons["Groove"]
        XCTAssertTrue(groove.waitForExistence(timeout: 5))
        app.scrollPlay(toShow: groove)
        groove.click()
        app.buttons["Start Groove"].click()
        let said = app.staticTexts[
            "PracticeKit could not reach your speakers or headphones. "
                + "Check Sound settings, then try again."]
        XCTAssertTrue(said.waitForExistence(timeout: 5))

        // Act
        app.radioButtons["Drone"].click()

        // Assert: the drone, with nothing said against it
        XCTAssertTrue(app.buttons["Start Drone"].waitForExistence(timeout: 5))
        XCTAssertFalse(said.exists)
    }
}
