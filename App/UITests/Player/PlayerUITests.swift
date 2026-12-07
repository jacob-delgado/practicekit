import XCTest

final class PlayerUITests: XCTestCase {
    private var library: FixtureLibrary?

    override func setUp() {
        continueAfterFailure = false
        library = FixtureLibrary(songs: ["Song A", "Song B"], songsWithoutStems: ["Song C"])
    }

    @MainActor
    private func launch() throws -> XCUIApplication {
        try XCTUnwrap(library).launch()
    }

    @MainActor
    func testTheLibraryListsEverySong() throws {
        // Act
        let app = try launch()

        // Assert
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 10))
        for song in ["Song A", "Song B", "Song C"] {
            XCTAssertTrue(sidebar.staticTexts[song].exists, "\(song) is listed")
        }
    }

    @MainActor
    func testChoosingASongOpensItsPlayer() throws {
        // Arrange
        let app = try launch()

        // Act
        app.outlines["Songs"].staticTexts["Song A"].click()

        // Assert
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.sliders["Speed"].exists)
    }

    @MainActor
    func testRaiseKeyShiftsTheKeyUpASemitone() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        let raise = app.buttons["Raise Key"]
        XCTAssertTrue(raise.waitForExistence(timeout: 10))

        // Act
        raise.click()

        // Assert
        let key = app.staticTexts.matching(
            NSPredicate(format: "label == 'Key' AND value ENDSWITH[c] 'up 1 semitone'"))
        XCTAssertTrue(key.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testPlayTogglesToPauseAndBack() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))

        // Act: play
        app.buttons["Play"].click()

        // Assert: the button now pauses
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))

        // Act: pause with the keyboard
        app.typeKey(" ", modifierFlags: [])

        // Assert: and plays again
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheMixerMutesTheGuitar() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))

        // Act
        app.buttons["Show Mixer"].click()
        let mute = app.switches["Mute Guitar & Other"]
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.click()

        // Assert
        XCTAssertEqual(mute.value as? Int, 1)
    }

    @MainActor
    func testHearOnlyTheLowsByKeyAndTheMixerSaysSo() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))

        // Act
        app.typeKey("1", modifierFlags: [.command, .control])

        // Assert
        app.buttons["Show Mixer"].click()
        let names = ["Whole Song", "Lows", "Low Mids", "High Mids", "Highs"]
        let hear = app.popUpButtons.matching(NSPredicate(format: "value IN %@", names)).firstMatch
        XCTAssertTrue(hear.waitForExistence(timeout: 5))
        XCTAssertEqual(hear.value as? String, "Lows")
    }

    @MainActor
    func testASongReopensWithItsMixAndSpeed() throws {
        // Arrange: mute the guitar and slow Song A down
        let app = try launch()
        let sidebar = app.outlines["Songs"]
        sidebar.staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Show Mixer"].click()
        let mute = app.switches["Mute Guitar & Other"]
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.click()
        let mutedNow = app.switches.matching(
            NSPredicate(format: "label == 'Mute Guitar & Other' AND value == 1"))
        XCTAssertTrue(mutedNow.firstMatch.waitForExistence(timeout: 5), "the click mutes it")
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].waitForExistence(timeout: 5), "the key slows it")

        // Act: open another song, then come back. Play is on screen the
        // whole time, so wait for each song's own speed instead.
        sidebar.staticTexts["Song B"].click()
        let songBOpened = app.staticTexts["100%"].waitForExistence(timeout: 10)
        sidebar.staticTexts["Song A"].click()

        // Assert
        XCTAssertTrue(songBOpened, "Song B opens at its own speed")
        XCTAssertTrue(
            app.staticTexts["95%"].waitForExistence(timeout: 10), "Song A keeps its speed")
        // The toolbar button names the mixer's state; the switch itself may
        // be redrawing for the song just opened.
        if app.buttons["Show Mixer"].exists { app.buttons["Show Mixer"].click() }
        let muted = app.switches.matching(
            NSPredicate(format: "label == 'Mute Guitar & Other' AND value == 1"))
        XCTAssertTrue(muted.firstMatch.waitForExistence(timeout: 5), "Song A keeps its mix")
    }

    @MainActor
    func testASongWithoutStemsSaysWhyItCannotPlay() throws {
        // Arrange
        let app = try launch()

        // Act
        app.outlines["Songs"].staticTexts["Song C"].click()

        // Assert: and offers to import it again
        XCTAssertTrue(app.staticTexts["Stems Not Found"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Import Again…"].exists)
    }

    @MainActor
    func testThePlayerWithItsMixerPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Show Mixer"].click()

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testPracticeThisSongPlansTodaysSessionWithIt() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        let banner = app.staticTexts["Just playing: counted as playing, not practice"]

        // Act
        let showsBanner = banner.waitForExistence(timeout: 5)
        app.buttons["Practice This Song"].click()

        // Assert
        XCTAssertTrue(showsBanner, "the banner says what playing records")
        XCTAssertTrue(app.buttons["Song to work on today: Song A"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testANewSongGetsSuggestedSectionsToConfirm() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()

        // Act: the suggestions arrive after the stems are read
        let suggested = app.buttons.matching(NSPredicate(format: "label CONTAINS ', suggested'"))

        // Assert
        XCTAssertTrue(suggested.firstMatch.waitForExistence(timeout: 30))
        XCTAssertGreaterThanOrEqual(suggested.count, 3)
    }

    @MainActor
    func testASongWithBeatsOffersAClickAndAKeyGuess() throws {
        // Arrange: the long song, whose drums pulse at 120 BPM
        let app = FixtureLibrary(songs: ["Song Long", "Song B"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))

        // Act
        app.outlines["Songs"].staticTexts["Song Long"].click()

        // Assert: once the beats are found, a click to turn on; and a key
        let click = app.checkBoxes["Click on the song's beats"]
        XCTAssertTrue(click.waitForExistence(timeout: 30))
        click.click()
        XCTAssertEqual(click.value as? Int, 1)
        app.radioButtons["3"].click()
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH 'Probably ' OR value BEGINSWITH 'Probably '")
            ).firstMatch
                .exists)
        try app.auditAccessibility()

        // And the click and its 3/4 are kept for the song
        app.outlines["Songs"].staticTexts["Song B"].click()
        let songBClick = app.checkBoxes.matching(
            NSPredicate(format: "label == %@ AND value == 0", "Click on the song's beats"))
        XCTAssertTrue(
            songBClick.firstMatch.waitForExistence(timeout: 30), "Song B has its own click, off")
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(click.waitForExistence(timeout: 30))
        XCTAssertEqual(click.value as? Int, 1)
        XCTAssertEqual(app.radioButtons["3"].value as? Int, 1)
    }

    @MainActor
    func testRecordingKeepsATakeThatCanBeMutedAndDeleted() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 10))

        // Act: R records (and plays) for a couple of seconds, R again stops
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].waitForExistence(timeout: 5))
        sleep(2)
        app.typeKey("r", modifierFlags: [])

        // Assert: one take, heard; then muted, then deleted (each read back
        // from disk off the main thread, so waited for)
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
            .firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 5))
        XCTAssertEqual(take.value as? Int, 1)
        take.click()
        let muted = expectation(for: NSPredicate(format: "value == 0"), evaluatedWith: take)
        wait(for: [muted], timeout: 5)
        try app.auditAccessibility()
        app.buttons["Delete Take 1"].click()
        XCTAssertTrue(take.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testRecordingWithTheMicrophoneRefusedSaysHowToAllowIt() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.microphoneRefused = true
        let app = library.launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 10))

        // Act
        app.typeKey("r", modifierFlags: [])

        // Assert: not recording silence, and the way to allow it
        XCTAssertTrue(app.buttons["Open Privacy Settings…"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Stop Recording"].exists)
    }

    @MainActor
    func testLeavingTheSongWhileRecordingKeepsTheTake() throws {
        // Arrange: recording along with a 64-second song, long enough that
        // it can't end (and the take with it) before the song is left
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 30))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].waitForExistence(timeout: 5))
        sleep(2)
        XCTAssertTrue(app.buttons["Stop Recording"].exists, "still recording as the song is left")

        // Act: to Today and back, without stopping first
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()

        // Assert: the take was kept as the song was left
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
            .firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 10))
    }

    @MainActor
    func testATakeThatCantBeSavedSaysSo() throws {
        // Arrange: a song whose takes can't be written
        let app = FixtureLibrary(songs: ["Song Unsaved"]).launch()
        app.outlines["Songs"].staticTexts["Song Unsaved"].click()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 10))

        // Act
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].waitForExistence(timeout: 5))
        sleep(1)
        app.typeKey("r", modifierFlags: [])

        // Assert
        let problem = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@ OR label BEGINSWITH %@", "Couldn't save the take",
                "Couldn't save the take")
        ).firstMatch
        XCTAssertTrue(problem.waitForExistence(timeout: 10))
    }

    @MainActor
    func testADamagedFileBesideTheSongIsSetAsideAndSaid() throws {
        // Arrange: a song whose sections file is damaged
        let app = FixtureLibrary(songs: ["Song Damaged"]).launch()

        // Act
        app.outlines["Songs"].staticTexts["Song Damaged"].click()

        // Assert: said once, with where it is kept, and nothing to try again
        let problem = app.groups["Library problem"]
        XCTAssertTrue(problem.waitForExistence(timeout: 10))
        let said = problem.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "sections.damaged.json",
                "sections.damaged.json")
        ).firstMatch
        XCTAssertTrue(said.exists)
        XCTAssertFalse(problem.buttons["Try Again"].exists)
    }

    @MainActor
    func testATakeThatCantBePlayedIsSaidAndCanBeDeleted() throws {
        // Arrange: a song with a take whose sound was damaged
        let app = FixtureLibrary(songs: ["Song Unplayable"]).launch()
        let said = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "its sound couldn't be read",
                "its sound couldn't be read")
        ).firstMatch

        // Act: open the song
        app.outlines["Songs"].staticTexts["Song Unplayable"].click()

        // Assert: said, with the way to delete it
        XCTAssertTrue(said.waitForExistence(timeout: 10))
        try app.auditAccessibility()

        // Act: delete it
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete the Take from"))
            .firstMatch.click()

        // Assert: gone
        XCTAssertTrue(said.waitForNonExistence(timeout: 5))
    }
}
