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
            NSPredicate(format: "label == 'Key' AND value == 'Up 1 semitone'"))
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
    func testALoopShowsItsPassAndCanStopAfterSome() throws {
        // Arrange
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))

        // Act: play a moment from the start, then end a loop there
        app.buttons["Play"].click()
        XCTAssertTrue(
            Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("]", modifierFlags: [])
        XCTAssertTrue(
            app.radioButtons["3 passes"].waitForExistence(timeout: 5),
            "the stop-after choices appear")
        app.radioButtons["3 passes"].click()

        // Assert
        let pass = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Pass ' OR value BEGINSWITH 'Pass '"))
        XCTAssertTrue(pass.firstMatch.exists, "the pass is shown")
        // The loop is about a second long: three passes end it by itself.
        XCTAssertTrue(
            app.buttons["Play"].waitForExistence(timeout: 10), "playback stops after three passes")
        try app.auditAccessibility()
    }

    @MainActor
    func testALoopSavedAsASectionAppearsAboveTheWaveform() throws {
        // Arrange: loop the opening second
        let app = try launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app))
        app.typeKey("]", modifierFlags: [])

        // Act: save it as a section
        app.typeKey("s", modifierFlags: [.command, .option])
        XCTAssertTrue(app.sheets.staticTexts["Save Loop as Section"].waitForExistence(timeout: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Chorus")
        app.sheets.buttons["Save"].click()

        // Assert
        let chorus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chorus, '"))
            .firstMatch
        XCTAssertTrue(chorus.waitForExistence(timeout: 5))
        // Pause first: while the loop plays the clock and playhead change
        // every frame, and the audit can time out waiting for them to settle.
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testASongWithoutStemsSaysWhyItCannotPlay() throws {
        // Arrange
        let app = try launch()

        // Act
        app.outlines["Songs"].staticTexts["Song C"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Stems Not Found"].waitForExistence(timeout: 10))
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

    /// Whether the play clock shows a time past the start: waiting for one
    /// exact second can miss it between accessibility snapshots.
    @MainActor
    private static func clockMoved(in app: XCUIApplication) -> Bool {
        app.staticTexts.matching(
            NSPredicate(format: "label MATCHES '0:0[1-3]' OR value MATCHES '0:0[1-3]'")
        )
        .firstMatch.waitForExistence(timeout: 5)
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

        // Assert: one take, heard; then muted, then deleted
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
            .firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 5))
        XCTAssertEqual(take.value as? Int, 1)
        take.click()
        XCTAssertEqual(take.value as? Int, 0)
        try app.auditAccessibility()
        app.buttons["Delete Take 1"].click()
        XCTAssertFalse(take.waitForExistence(timeout: 2))
    }

    @MainActor
    func testALoopsEndMovesABeatAtATimeByKey() throws {
        // Arrange: Song 120 (a beat is half a second), a loop ended a moment
        // in, then paused
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("]", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        let label = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Loop ' OR value BEGINSWITH 'Loop '")
        ).firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        let before = Self.loopEnd(of: label)

        // Act: Option-Shift-Right, the end a beat later
        app.typeKey(.rightArrow, modifierFlags: [.option, .shift])

        // Assert
        let moved = expectation(
            for: NSPredicate { _, _ in abs(Self.loopEnd(of: label) - before - 0.5) < 0.05 },
            evaluatedWith: label)
        wait(for: [moved], timeout: 5)
    }

    /// The end of the loop a "Loop 0:00.0–0:01.2" label shows, in seconds.
    private static func loopEnd(of label: XCUIElement) -> Double {
        let text = (label.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? label.label
        guard let end = text.split(separator: "–").last else { return -1 }
        let parts = end.split(separator: ":")
        guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1])
        else { return -1 }
        return minutes * 60 + seconds
    }
}
