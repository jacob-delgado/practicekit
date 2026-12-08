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
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        XCTAssertTrue(
            app.staticTexts["100%"].waitForExistence(timeout: 10), "the song at full speed")
        app.buttons["I'm stuck"].click()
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
    func testASongThatCanNoLongerPlayTakesNoRunsAndOffersItsImport() throws {
        // Arrange: a session on Song A's step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))

        // Act: Song A's separated tracks deleted in Settings
        app.typeKey(",", modifierFlags: .command)
        app.toolbars.buttons["Library"].click()
        app.buttons["Delete Stems of Song A"].click()
        app.buttons["Delete Stems"].click()
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()

        // Assert: a way forward, and no run of a song that can't play
        XCTAssertTrue(app.buttons["Import Again…"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["It Was Clean"].isEnabled)
        XCTAssertFalse(app.buttons["I'm stuck"].isEnabled)
    }

    @MainActor
    func testASongWhoseTracksCantBeReadTakesNoRuns() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Unreadable"]).launch()

        // Act: a session on its step
        app.startSession(song: "Song Unreadable")

        // Assert: it says so, and takes no cold run by button
        XCTAssertTrue(app.staticTexts["Can't Play This Song"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["It Was Clean"].isEnabled)

        // Act: Clean by key, as a page-turner pedal sends it, and as a
        // MIDI pedal sends it
        app.typeKey(.return, modifierFlags: [])
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Pedal: Clean"].click()

        // Assert: the cold run is still to come, so nothing was recorded
        XCTAssertFalse(app.buttons["Clean"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["It Was Clean"].exists)
    }

    @MainActor
    func testTheColdRunIsSaidWithItsTempo() throws {
        // Arrange: Song 120's cold run due, the song loaded at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].waitForExistence(timeout: 10), "the song at full speed")

        // Act
        app.buttons["It Was Clean"].click()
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
        app.buttons["It Was Clean"].click()
        let said = "Cold run: clean at full speed (120 BPM), with the guitar off"
        let coachSaysIt = app.staticTexts[said].waitForExistence(timeout: 5)
        app.stopSession()

        // Assert: the coach says it, then Session Saved
        XCTAssertTrue(coachSaysIt, said)
        XCTAssertTrue(
            app.sheets.staticTexts["Clean at full speed (120 BPM), with the guitar off"].exists)
    }

    @MainActor
    func testLoopingASectionStartsTheCountAgainAndSaysWhatItCountsFor() throws {
        // Arrange: Song Parts 120's cold run, then three clean of the whole
        // song
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }
        let dots = { (count: Int) in
            app.descendants(matching: .any)["\(count) of 5 clean in a row"]
        }
        XCTAssertTrue(dots(3).waitForExistence(timeout: 5))

        // Act: loop the chorus: its count from none
        app.loopSection("Chorus")
        let startsAgain = dots(0).waitForExistence(timeout: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: the chorus alone, counted from its first run
        XCTAssertTrue(startsAgain)
        XCTAssertTrue(app.staticTexts["Clean in a row: Chorus alone"].exists)
        XCTAssertTrue(dots(1).waitForExistence(timeout: 5))
    }

    @MainActor
    func testAColdRunDueWithALoopOnSaysToClearIt() throws {
        // Arrange: Song Parts 120's cold run due
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))

        // Act
        app.loopSection("Chorus")

        // Assert
        let warning = "Today's cold run is the whole song: clear the loop first."
        XCTAssertTrue(app.staticTexts[warning].waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testALoopThatIsntASectionCanBeSavedAsOneFromTheCoach() throws {
        // Arrange: Song 120's cold run, then a loop over its opening
        // second, paused
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        app.buttons["Play"].click()
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label MATCHES '0:0[1-3]' OR value MATCHES '0:0[1-3]'")
            ).firstMatch.waitForExistence(timeout: 5))
        app.typeKey("]", modifierFlags: [])
        app.buttons["Pause"].click()
        XCTAssertTrue(
            app.staticTexts["Clean in a row: a loop, which isn't charted"].waitForExistence(
                timeout: 5))

        // Act
        app.buttons["Save Loop as Section…"].click()
        XCTAssertTrue(app.sheets.staticTexts["Save Loop as Section"].waitForExistence(timeout: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Riff")
        app.sheets.buttons["Save"].click()

        // Assert: the count is the new section's, charted on its own line
        XCTAssertTrue(app.staticTexts["Clean in a row: Riff alone"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save Loop as Section…"].exists)
    }
}
