import XCTest

/// A song that can't load or reach the speakers, what plays along on
/// Play that can't, or Play's amp stopped under it, says why and offers a
/// way on.
final class CantPlayUITests: UITestCase {
    /// The window is titled for the song that can't play.
    @MainActor
    func testASongWhoseTracksWereDeletedOffersToImportItAgain() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], songsWithoutStems: ["Song C"]).launch()
        let song = app.outlines["Songs"].staticTexts["Song C"]
        XCTAssertTrue(song.appears(within: 10))

        // Act
        song.click()

        // Assert: and offers to import it again, with no mixer for it
        XCTAssertTrue(app.staticTexts["Can't Play “Song C”"].appears(within: 10))
        XCTAssertTrue(app.windows["Song C"].appears(within: 5), "the window titled for the song")
        XCTAssertTrue(app.buttons["Import Again…"].exists)
        XCTAssertFalse(app.buttons["Show Mixer"].exists)
    }

    @MainActor
    func testASongThatCantPlayOffersToImportItAgainFromItsRow() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], songsWithoutStems: ["Song C"]).launch()
        let song = app.outlines["Songs"].staticTexts["Song C"]
        XCTAssertTrue(song.appears(within: 10))

        // Act
        song.rightClick()

        // Assert: the way on its screen offers, from the sidebar too
        XCTAssertTrue(app.menuItems["Import Again…"].appears(within: 5))
    }

    @MainActor
    func testASongWhoseTracksCantBeReadOffersAWayOn() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Unreadable"]).launch()
        let song = app.outlines["Songs"].staticTexts["Song Unreadable"]
        XCTAssertTrue(song.appears(within: 10))

        // Act
        song.click()

        // Assert: where the files are, and importing it again, with no
        // mixer: the player was made for it, and its load failed
        XCTAssertTrue(app.staticTexts["Can't Play “Song Unreadable”"].appears(within: 10))
        XCTAssertTrue(app.buttons["Show in Finder"].exists)
        XCTAssertTrue(app.buttons["Import Again…"].exists)
        XCTAssertFalse(app.buttons["Show Mixer"].exists)

        // Assert: the bar says it can't play, not to choose a song, in the
        // page's words
        XCTAssertTrue(
            Self.barDisplay(saying: "Can't play: try again, or import it again.", in: app).exists,
            "the bar's line, in the page's words")
    }

    /// Beside the rig's controls the bar's line is shorter, "Can't play:
    /// try again.", and heard as the whole of it: what the page offers.
    /// It doesn't check which form shows: run without the shorter forms'
    /// labels, it failed at this window, so the short form showed; a bar
    /// that gives the long form room here would let it pass without them.
    @MainActor
    func testTheBarsShorterCantPlayLineIsHeardWhole() throws {
        // Arrange: the rig on, its controls taking the bar's room
        let app = FixtureLibrary(songs: ["Song Unreadable"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the library open")
        app.outlines["Songs"].staticTexts["Play"].click()
        app.buttons["Turn Amp On"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Turn Amp Off"].appears(within: 5), "the rig on")

        // Act
        app.outlines["Songs"].staticTexts["Song Unreadable"].click()

        // Assert
        XCTAssertTrue(
            app.staticTexts["Can't Play “Song Unreadable”"].appears(within: 10),
            "the song's page says it can't play")
        XCTAssertTrue(
            Self.barDisplay(saying: "Can't play: try again, or import it again.", in: app).exists,
            "the bar's shorter line, heard whole")
    }

    @MainActor
    func testTracksThatDontLineUpAreNotBlamedOnTheSpeakers() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Mismatched"]).launch()
        let song = app.outlines["Songs"].staticTexts["Song Mismatched"]
        XCTAssertTrue(song.appears(within: 10))

        // Act
        song.click()

        // Assert: the files, and importing it again; not Sound settings
        XCTAssertTrue(app.staticTexts["Can't Play “Song Mismatched”"].appears(within: 10))
        XCTAssertTrue(app.buttons["Show in Finder"].exists)
        XCTAssertTrue(app.buttons["Import Again…"].exists)
        XCTAssertFalse(app.buttons["Open Sound Settings"].exists)
    }

    @MainActor
    func testASongThatCantReachTheSpeakersSendsYouToSoundSettings() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.soundUnavailable = true
        let app = library.launch()
        let song = app.outlines["Songs"].staticTexts["Song A"]
        XCTAssertTrue(song.appears(within: 10))

        // Act
        song.click()

        // Assert: Sound settings and Try Again, not a new import
        XCTAssertTrue(app.staticTexts["Can't Play “Song A”"].appears(within: 10))
        XCTAssertTrue(app.buttons["Open Sound Settings"].exists)
        XCTAssertTrue(app.buttons["Try Again"].exists)
        XCTAssertFalse(app.buttons["Import Again…"].exists)

        // Assert: the bar says it can't play, not to choose a song, and
        // what to do
        XCTAssertTrue(
            Self.barDisplay(saying: "Can't play: check Sound settings.", in: app).exists,
            "the bar's line, and what to do")
    }

    @MainActor
    func testAPlayAlongThatCouldNotStartIsNoLongerSaidOnceAnotherIsChosen() throws {
        // Arrange: a groove that couldn't reach the speakers, saying so
        var library = FixtureLibrary(songs: ["Song A"], screen: "800x600")
        library.soundUnavailable = true
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        let groove = app.radioButtons["Groove"]
        XCTAssertTrue(groove.appears(within: 5))
        app.scrollPlay(toShow: groove)
        groove.click()
        app.buttons["Start Groove"].click()
        let said = app.staticTexts[
            "PracticeKit could not reach your speakers or headphones. "
                + "Check Sound settings, then try again."]
        XCTAssertTrue(said.appears(within: 5))

        // Act
        app.radioButtons["Drone"].click()

        // Assert: the drone, with nothing said against it
        XCTAssertTrue(app.buttons["Start Drone"].appears(within: 5))
        XCTAssertFalse(said.exists)
    }

    /// The sound devices changing under the rig as it starts stops it,
    /// and Play's note says so in its top button's words; away from Play,
    /// the bar keeps Amp Stopped, which opens Play again, and in a
    /// session keeps its sign at the bar's end, named, which opens Play
    /// as well; on Play, scrolled past its note, the bar's sign scrolls
    /// back to it. Under UI test the rig has no engine, so the change is
    /// the hook's (`soundDevicesChangeAsPlayStartsAgain`);
    /// `RigPlayerTests` pins that a real engine's change stops the rig and
    /// tells Play.
    @MainActor
    func testTheAmpStopsAndSaysSoAsTheSoundDevicesChange() throws {
        // Arrange: the amp on and off, the devices to change at the next
        // start
        var library = FixtureLibrary(songs: ["Song A"])
        library.soundDevicesChangeAsPlayStartsAgain = true
        let app = library.launch()
        let play = app.outlines["Songs"].staticTexts["Play"]
        XCTAssertTrue(play.appears(within: 10))
        play.click()
        app.buttons["Turn Amp On"].click()
        let turnOff = app.buttons["Turn Amp Off"].firstMatch
        XCTAssertTrue(turnOff.appears(within: 5), "on at its first start")
        turnOff.click()

        // Act
        app.buttons["Turn Amp On"].firstMatch.click()

        // Assert: stopped, saying why, its button ready to play again
        let note = app.staticTexts[
            "Your Mac's sound devices changed, so the amp stopped. Choose Turn Amp On to play again."
        ]
        XCTAssertTrue(note.appears(within: 5), "Play's note says the sound devices changed")
        XCTAssertTrue(app.buttons["Turn Amp On"].exists, "the amp is off, its button ready")

        // Act: away from Play
        app.outlines["Songs"].staticTexts["Song A"].click()

        // Assert: the bar keeps it said
        let ampStopped = app.groups["PlayerBar"].buttons["Amp Stopped"]
        XCTAssertTrue(ampStopped.appears(within: 5), "the bar says the amp stopped")

        // Act: back by it
        ampStopped.click()

        // Assert: Play, saying why
        XCTAssertTrue(note.appears(within: 5), "Amp Stopped opens Play, its note saying why")

        // Act: a session
        app.outlines["Songs"].staticTexts["Today"].click()
        app.startSession(song: "Song A")

        // Assert: the bar's end keeps it said, its sign named
        XCTAssertTrue(
            ampStopped.appears(within: 5), "in a session, the sign at the bar's end, named")

        // Act: by it, in the session
        ampStopped.click()

        // Assert: Play again, saying why
        XCTAssertTrue(
            note.appears(within: 5), "Amp Stopped opens Play from a session, its note saying why")

        // Act: Play scrolled to its foot, the looper's
        let page = app.scrollViews.containing(.button, identifier: "Turn Amp On").firstMatch
        app.scrollPlay(toShow: page.disclosureTriangles.firstMatch)

        // Assert: the note out of sight
        XCTAssertFalse(note.isHittable, "Play's note is out of sight at the page's foot")

        // Act: by the bar's sign, on Play
        ampStopped.click()

        // Assert: Play brings its note into sight
        XCTAssertTrue(
            note.satisfies(within: 5) { $0.isHittable },
            "Amp Stopped on Play scrolls back to the note saying why")
    }
}

extension CantPlayUITests {
    /// The bar's display, read as one text, saying `words` among its lines.
    @MainActor
    private static func barDisplay(saying words: String, in app: XCUIApplication) -> XCUIElement {
        app.groups["PlayerBar"].staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)
        ).firstMatch
    }
}
