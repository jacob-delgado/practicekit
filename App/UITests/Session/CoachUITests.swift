import XCTest

/// The coach's help does what it says when the person takes it (#50).
final class CoachUITests: XCTestCase {
    /// A session on its song step, asking for help.
    @MainActor
    private func stuckInASession() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        // Song A as today's song, so the session's step plays it.
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song A"].click()
        app.sheets.buttons["Done"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        XCTAssertTrue(
            app.staticTexts["100%"].waitForExistence(timeout: 10), "the song at full speed")
        app.buttons["I'm Stuck"].click()
        return app
    }

    @MainActor
    func testTakingSlowDownSlowsTheSong() throws {
        // Arrange
        let app = stuckInASession()
        let slowDown = app.buttons["Try: Slow down 10 BPM."]
        XCTAssertTrue(slowDown.waitForExistence(timeout: 5))

        // Act
        slowDown.click()

        // Assert: slower than it was, and the suggestion is being tried
        XCTAssertTrue(app.staticTexts["Trying It"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["100%"].exists)
    }

    @MainActor
    func testTakingASmallerLoopLoopsAroundHere() throws {
        // Arrange
        let app = stuckInASession()
        let smaller = app.buttons["Try: Make the loop smaller: two bars around the change."]
        XCTAssertTrue(smaller.waitForExistence(timeout: 5))

        // Act
        smaller.click()

        // Assert: a loop now, which can be cleared
        XCTAssertTrue(app.buttons["Clear Loop"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheRunButtonsKeyCapsAreNoElementsOfTheirOwn() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act: a session on Song A's step
        app.startSession(song: "Song A")

        // Assert: the cold run's buttons, their keys said in the buttons'
        // hints rather than read out as text beside them
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["↩ Return"].exists)
        XCTAssertFalse(app.staticTexts["⌫ Delete"].exists)

        // Act: the cold run played, by its key
        app.typeKey(.return, modifierFlags: [])

        // Assert: the count's Clean and Miss, the same
        XCTAssertTrue(app.staticTexts["Next: 5 clean in a row"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["↩ Return"].exists)
        XCTAssertFalse(app.staticTexts["⌫ Delete"].exists)
    }

    @MainActor
    func testFeelingTenseOffersItsHelp() throws {
        // Arrange: a session on Song A's step, its cold run played
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()

        // Act
        app.buttons["Feeling Tense"].click()

        // Assert: the help, headed as it was asked for
        XCTAssertTrue(app.staticTexts["Feeling tense"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Got It"].exists)
    }

    @MainActor
    func testAPassSaysWhatItMeansAndTheTempoForNextTime() throws {
        // Arrange: Song 120 slowed to 95% (114 BPM), its cold run played
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].waitForExistence(timeout: 10), "the song at full speed")
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].waitForExistence(timeout: 5))
        app.buttons["Clean"].click()

        // Act: five clean in a row, on the first day it's played
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }

        // Assert: what passing means, the ladder, the tempo to play next, and
        // what to do with the rest of the step
        XCTAssertTrue(app.staticTexts["Passed: 5 clean in a row."].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.staticTexts[
                "That wasn't luck: 5 in a row at 114\u{A0}BPM. Pass 114 on another day and it goes up."
            ].exists)
        XCTAssertTrue(app.staticTexts["Next time: 114\u{A0}BPM again."].exists)
        XCTAssertTrue(
            app.staticTexts[
                "Try a few at 120 (misses are fine), loop the hardest bars, then end with one clean at 114."
            ].exists)
    }

    @MainActor
    func testATempoCorrectedAfterAPassMovesNextTimesTempo() throws {
        // Arrange: Song 120 passed at 95% (114 BPM)
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].waitForExistence(timeout: 10), "the song at full speed")
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].waitForExistence(timeout: 5))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(
            app.staticTexts["Next time: 114\u{A0}BPM again."].waitForExistence(timeout: 5))
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))

        // Act: the song's tempo halved, to 60
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the pass and next time at the tempo kept, stepping up to
        // the song's new full speed
        XCTAssertTrue(
            app.staticTexts["Next time: 57\u{A0}BPM again."].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.staticTexts[
                "That wasn't luck: 5 in a row at 57\u{A0}BPM. Pass 57 on another day and it goes up."
            ]
            .exists)
        XCTAssertTrue(
            app.staticTexts[
                "Try a few at 60 (misses are fine), loop the hardest bars, then end with one clean at 57."
            ].exists)
    }

    @MainActor
    func testASongThatCanNoLongerPlayTakesNoRunsAndOffersItsImport() throws {
        // Arrange: a session on Song A's step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))

        // Act: Song A's separated tracks deleted in Settings
        app.typeKey(",", modifierFlags: .command)
        app.toolbars.buttons["Library"].click()
        app.buttons["Delete Tracks of Song A"].click()
        app.buttons["Delete Tracks"].click()
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()

        // Assert: a way forward, and no run of a song that can't play
        XCTAssertTrue(app.buttons["Import Again…"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Clean"].isEnabled)
        XCTAssertFalse(app.buttons["I'm Stuck"].isEnabled)
    }

    @MainActor
    func testASongWhoseTracksAreGoneCanBePlayedWithTheClick() throws {
        // Arrange: Song 120's tracks deleted during its step
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.typeKey(",", modifierFlags: .command)
        app.toolbars.buttons["Library"].click()
        app.buttons["Delete Tracks of Song 120"].click()
        app.buttons["Delete Tracks"].click()
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(app.buttons["Play It with the Click"].waitForExistence(timeout: 10))

        // Act
        app.buttons["Play It with the Click"].click()

        // Assert: what to do, runs count again, and the tracks can still
        // come back
        let said =
            "Play Song 120 to the click, starting at 120 BPM. Change the tempo in the bar below "
            + "if you need to, and mark each run as you would with the song. Runs to the click "
            + "alone count for today, not toward playing the song with its tracks."
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", said, said))
                .firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Clean"].isEnabled)
        XCTAssertTrue(app.buttons["Import Again…"].exists)

        // Act: the cold run, to the click
        app.buttons["Clean"].click()

        // Assert: said as played to the click, not with the guitar off
        let coldRun = app.staticTexts.matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH 'Cold run: clean' AND label ENDSWITH ', to the click alone')"
                    + " OR (value BEGINSWITH 'Cold run: clean' AND value ENDSWITH ', to the click alone')"
            ))
        XCTAssertTrue(coldRun.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(
            app.staticTexts.matching(
                NSPredicate(
                    format: "label CONTAINS 'guitar off' OR value CONTAINS 'guitar off'")
            ).firstMatch.exists)
    }

    @MainActor
    func testASongWhoseTracksCantBeReadTakesNoRuns() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Unreadable"]).launch()

        // Act: a session on its step
        app.startSession(song: "Song Unreadable")

        // Assert: it says so, and takes no cold run by button
        XCTAssertTrue(app.staticTexts["Can't Play This Song"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Clean"].isEnabled)

        // Act: Clean by key, as a page-turner pedal sends it, and as a
        // MIDI pedal sends it
        app.typeKey(.return, modifierFlags: [])
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Pedal: Clean"].click()

        // Assert: the cold run is still to come, so nothing was recorded
        XCTAssertFalse(app.staticTexts["Next: 5 clean in a row"].waitForExistence(timeout: 2))
        XCTAssertTrue(
            app.staticTexts[
                "Cold run first: play Song Unreadable once, before practicing it. A miss is normal: it shows what to work on today."
            ].exists)
    }

    @MainActor
    func testTheColdRunIsSaidWithItsTempo() throws {
        // Arrange: Song 120's cold run due, the song loaded at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].waitForExistence(timeout: 10), "the song at full speed")

        // Act
        app.buttons["Clean"].click()
        let said = "Cold run: clean at full speed (120 BPM)"
        let coachSaysIt = app.staticTexts[said].waitForExistence(timeout: 5)
        app.stopSession()

        // Assert: the coach says it, then Session Saved
        XCTAssertTrue(coachSaysIt, said)
        XCTAssertTrue(app.sheets.staticTexts["Clean at full speed (120 BPM)"].exists)
    }

    @MainActor
    func testAColdRunWithTheGuitarMutedSaysSo() throws {
        // Arrange: Song 120's cold run due, its guitar part muted
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].waitForExistence(timeout: 10), "the song at full speed")
        app.buttons["Show Mixer"].click()
        let mute = app.switches["Mute Guitar & Other"]
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.click()

        // Act
        app.buttons["Clean"].click()
        let said = "Cold run: clean at full speed (120 BPM), with the song's guitar off"
        let coachSaysIt = app.staticTexts[said].waitForExistence(timeout: 5)
        app.stopSession()

        // Assert: the coach says it, then Session Saved
        XCTAssertTrue(coachSaysIt, said)
        XCTAssertTrue(
            app.sheets.staticTexts["Clean at full speed (120 BPM), with the song's guitar off"]
                .exists)
    }
}
