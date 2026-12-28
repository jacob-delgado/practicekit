import XCTest

final class PlayerUITests: UITestCase {
    private var library: FixtureLibrary?

    override func setUp() {
        super.setUp()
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
        XCTAssertTrue(sidebar.appears(within: 10))
        for song in ["Song A", "Song B", "Song C"] {
            XCTAssertTrue(sidebar.staticTexts[song].exists, "\(song) is listed")
        }
    }

    /// Also checks the bar's song volume slider is named once: macOS
    /// joins a hidden label view and an accessibility label with the same
    /// words, which VoiceOver read twice and an exact query never found.
    @MainActor
    func testChoosingASongOpensItsPlayer() throws {
        // Arrange
        let app = try launch()

        // Act
        app.outlines["Songs"].staticTexts["Song A"].click()

        // Assert
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        XCTAssertTrue(app.sliders["Speed"].exists)
        XCTAssertTrue(app.sliders["Song volume"].appears(within: 5), "the song volume, named once")
    }

    @MainActor
    func testPlayTogglesToPauseAndBack() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act: play
        app.buttons["Play"].click()

        // Assert: the button now pauses
        XCTAssertTrue(app.buttons["Pause"].appears(within: 5))

        // Act: pause with the keyboard
        app.typeKey(" ", modifierFlags: [])

        // Assert: and plays again
        XCTAssertTrue(app.buttons["Play"].appears(within: 5))
    }

    @MainActor
    func testTheMixerMutesTheGuitar() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act
        app.buttons["Show Mixer"].click()
        let mute = app.switches["Mute Guitar & Other"]
        XCTAssertTrue(mute.appears(within: 5))
        mute.click()

        // Assert
        XCTAssertEqual(mute.value as? Int, 1)
    }

    @MainActor
    func testHearOnlyTheLowsByKeyAndTheMixerSaysSo() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act
        app.typeKey("1", modifierFlags: [.command, .control])

        // Assert: at the mixer's end, which the form draws only in view
        app.buttons["Show Mixer"].click()
        let mixer = app.scrollViews.containing(.radioGroup, identifier: "Drums speaker").firstMatch
        XCTAssertTrue(mixer.appears(within: 5))
        mixer.scroll(byDeltaX: 0, deltaY: -3_000)
        let lows = app.radioButtons.matching(
            NSPredicate(format: "label BEGINSWITH 'Pick out a range, Lows:' AND value == 1"))
        XCTAssertTrue(lows.firstMatch.appears(within: 5))
    }

    @MainActor
    func testASongReopensWithItsMixAndSpeed() throws {
        // Arrange: mute the guitar and slow Song A down
        let app = try launch()
        let sidebar = app.outlines["Songs"]
        sidebar.staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Show Mixer"].click()
        let mute = app.switches["Mute Guitar & Other"]
        XCTAssertTrue(mute.appears(within: 5))
        mute.click()
        let mutedNow = app.switches.matching(
            NSPredicate(format: "label == 'Mute Guitar & Other' AND value == 1"))
        XCTAssertTrue(mutedNow.firstMatch.appears(within: 5), "the click mutes it")
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 5), "the key slows it")

        // Act: open another song, then come back. Play is on screen the
        // whole time, so wait for each song's own speed instead.
        sidebar.staticTexts["Song B"].click()
        let songBOpened = app.staticTexts["100%"].appears(within: 10)
        sidebar.staticTexts["Song A"].click()

        // Assert
        XCTAssertTrue(songBOpened, "Song B opens at its own speed")
        XCTAssertTrue(
            app.staticTexts["95%"].appears(within: 10), "Song A keeps its speed")
        // The toolbar button names the mixer's state; the switch itself may
        // be redrawing for the song just opened.
        if app.buttons["Show Mixer"].exists { app.buttons["Show Mixer"].click() }
        let muted = app.switches.matching(
            NSPredicate(format: "label == 'Mute Guitar & Other' AND value == 1"))
        XCTAssertTrue(muted.firstMatch.appears(within: 5), "Song A keeps its mix")
    }

    @MainActor
    func testThePlayerWithItsMixerPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Show Mixer"].click()

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testPracticeThisSongPlansTodaysSessionWithIt() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        let banner = app.staticTexts["Just playing: counted as playing, not practice"]

        // Act
        let showsBanner = banner.appears(within: 5)
        app.buttons["Practice This Song"].click()

        // Assert
        XCTAssertTrue(showsBanner, "the banner says what playing records")
        XCTAssertTrue(app.buttons["Song to work on today: Song A"].appears(within: 5))
    }

    @MainActor
    func testANewSongGetsSuggestedSectionsToConfirm() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()

        // Act: the suggestions arrive after the stems are read
        let suggested = app.buttons.matching(NSPredicate(format: "label CONTAINS ', suggested'"))

        // Assert
        XCTAssertTrue(suggested.firstMatch.appears(within: 30))
        XCTAssertGreaterThanOrEqual(suggested.count, 3)
    }

    @MainActor
    func testASongWithBeatsOffersAClickAndAKeyGuess() throws {
        // Arrange: the long song, whose drums pulse at 120 BPM
        let app = FixtureLibrary(songs: ["Song Long", "Song B"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))

        // Act
        app.outlines["Songs"].staticTexts["Song Long"].click()

        // Assert: once the beats are found, a click to turn on; and a key
        let click = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(click.appears(within: 30))
        click.click()
        XCTAssertEqual(click.value as? Int, 1)
        app.radioButtons["3"].click()
        XCTAssertTrue(app.staticTexts.matching(.text(beginning: "Probably ")).firstMatch.exists)
        try app.auditAccessibility()

        // And the click and its 3/4 are kept for the song
        app.outlines["Songs"].staticTexts["Song B"].click()
        let songBClick = app.checkBoxes.matching(
            NSPredicate(
                format: "label == %@ AND value == 0", "Click along with the band")
        )
        XCTAssertTrue(
            songBClick.firstMatch.appears(within: 30), "Song B has its own click, off")
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(click.appears(within: 30))
        XCTAssertEqual(click.value as? Int, 1)
        XCTAssertEqual(app.radioButtons["3"].value as? Int, 1)
    }

    @MainActor
    func testRecordingKeepsATakeThatCanBeMutedAndDeleted() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()

        // Act: R records (and plays) the song to its end, which keeps it
        app.recordTheSongToItsEnd()

        // Assert: one take, heard; then muted, then deleted (each read back
        // from disk off the main thread, so waited for)
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
            .firstMatch
        XCTAssertTrue(take.appears(within: 5))
        XCTAssertEqual(take.value as? Int, 1)
        take.click()
        XCTAssertTrue(take.satisfies(within: 5) { $0.value as? Int == 0 })
        try app.auditAccessibility()
        app.buttons["Delete Take 1"].click()
        XCTAssertTrue(take.disappears(within: 5))
    }

    @MainActor
    func testRecordingWithTheMicrophoneRefusedSaysHowToAllowIt() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.microphoneRefused = true
        let app = library.launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].appears(within: 10))

        // Act
        app.typeKey("r", modifierFlags: [])

        // Assert: not recording silence, and the way to allow it
        XCTAssertTrue(app.buttons["Open Privacy Settings"].appears(within: 5))
        XCTAssertFalse(app.buttons["Stop Recording"].exists)
    }

    @MainActor
    func testLeavingTheSongWhileRecordingKeepsTheTake() throws {
        // Arrange: recording along with a 64-second song, long enough that
        // it can't end (and the take with it) before the song is left
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Record"].appears(within: 30))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5))
        // Recording a moment, so the take holds sound to keep.
        sleep(2)
        XCTAssertTrue(app.buttons["Stop Recording"].exists, "still recording as the song is left")

        // Act: to Today and back, without stopping first
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()

        // Assert: the take was kept as the song was left
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
            .firstMatch
        XCTAssertTrue(take.appears(within: 10))
    }

    /// A take stopped with Record that can't be saved is said in the
    /// library's notice, with Try Again saving the same take, as one
    /// saved as its song is left is: never only a line that loses it.
    @MainActor
    func testATakeThatCantBeSavedIsKeptToTryAgain() throws {
        // Arrange: a song whose takes can't be written
        let app = FixtureLibrary(songs: ["Song Unsaved"]).launch()
        app.outlines["Songs"].staticTexts["Song Unsaved"].click()
        XCTAssertTrue(app.buttons["Record"].appears(within: 10))

        // Act
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5))
        // Recording a moment, so the take holds sound to keep.
        sleep(1)
        app.typeKey("r", modifierFlags: [])

        // Assert: said in the notice, with Try Again. The notice already
        // says the takes couldn't be read as the song opened, so it is the
        // take's own sentence that is waited for.
        let banner = app.descendants(matching: .any)["Library problem"]
        let notSaved = banner.staticTexts.matching(
            .text(beginning: "Couldn't save your take recorded along with Song Unsaved"))
        XCTAssertTrue(notSaved.firstMatch.appears(within: 10))
        XCTAssertTrue(banner.buttons["Try Again"].exists)
    }

    /// A take that can't be saved as its song is left is said in the
    /// library's notice, with Try Again, not in an alert that loses it.
    @MainActor
    func testATakeThatCantBeSavedAsTheSongIsLeftIsKeptToTryAgain() throws {
        // Arrange: recording along with a song whose takes can't be
        // written, a minute long, so the song is left before it ends the
        // take itself, however slowly the click arrives
        let app = FixtureLibrary(songs: ["Long Song Unsaved"]).launch()
        app.outlines["Songs"].staticTexts["Long Song Unsaved"].click()
        XCTAssertTrue(app.buttons["Record"].appears(within: 10))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5))
        // Recording a moment, so the take holds sound to keep.
        sleep(1)

        // Act: to Today, without stopping first
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: said in the notice, and no alert. The notice already
        // says the takes couldn't be read as the song opened, so it is the
        // take's own sentence that is waited for.
        let banner = app.descendants(matching: .any)["Library problem"]
        let take = "your take recorded along with Long Song Unsaved"
        let notSaved = banner.staticTexts.matching(.text(beginning: "Couldn't save \(take)"))
        XCTAssertTrue(notSaved.firstMatch.appears(within: 10))
        XCTAssertFalse(app.dialogs.firstMatch.exists)

        // Act: Quit
        app.typeKey("q", modifierFlags: .command)

        // Assert: asked about the take, kept to try again, which Quit did
        let alert = app.dialogs.firstMatch
        XCTAssertTrue(alert.buttons["Try Again"].appears(within: 10))
        let still = alert.staticTexts.matching(.text(beginning: "Still couldn't save \(take)"))
        XCTAssertTrue(still.firstMatch.exists)
    }

    /// A take the journal keeps whose recording can't be played is
    /// listed, with Delete: one whose recording was damaged, and one whose
    /// recording is missing, as on a song's drive not connected. Delete
    /// moves the recording to the Trash, and Edit › Undo puts it back.
    /// `TakeFilesTests` pins which takes can't play and the Trash; the
    /// player listing the journal's rows (`PlayerModel.loadTakes`), and
    /// Delete and its Undo going through the journal (`deleteTake`), are
    /// the glue.
    @MainActor
    func testATakeThatCantBePlayedIsSaidAndCanBeDeleted() throws {
        // Arrange: a song with a take whose recording was damaged, and
        // one whose recording is missing
        let app = FixtureLibrary(songs: ["Song Unplayable"]).launch()
        let unreadable = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "its recording can't be read",
                "its recording can't be read")
        ).firstMatch
        let missing = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "its recording isn't in",
                "its recording isn't in")
        ).firstMatch
        let delete = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Delete the Take from"))

        // Act: open the song
        app.outlines["Songs"].staticTexts["Song Unplayable"].click()

        // Assert: both said, each with the way to delete it
        XCTAssertTrue(unreadable.appears(within: 10), "the damaged take said")
        XCTAssertTrue(missing.exists, "the missing take said")
        XCTAssertEqual(delete.count, 2, "a Delete for each")
        XCTAssertTrue(app.buttons["Try Again"].exists, "Try Again for the damaged take")
        try app.auditAccessibility()

        // Act: delete the damaged take, then undo it
        delete.firstMatch.click()
        XCTAssertTrue(unreadable.disappears(within: 5), "the damaged take deleted")
        app.typeKey("z", modifierFlags: .command)

        // Assert: put back
        XCTAssertTrue(unreadable.appears(within: 5), "Edit › Undo puts the damaged take back")

        // Act: delete both
        delete.firstMatch.click()
        XCTAssertTrue(unreadable.disappears(within: 5), "the damaged take deleted")
        delete.firstMatch.click()

        // Assert: gone
        XCTAssertTrue(missing.disappears(within: 5), "the missing take deleted")
    }
}
