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

    /// A session on `song`: its cold run, then a loop over its opening
    /// second or so, set with "]" as it plays, and the song paused.
    @MainActor
    private func loopingTheOpening(of song: String) -> XCUIApplication {
        let app = FixtureLibrary(songs: [song]).launch()
        app.startSession(song: song)
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        loopTheOpening(in: app)
        XCTAssertTrue(
            app.staticTexts["Clean in a row: a loop, which isn't charted"].waitForExistence(
                timeout: 5))
        return app
    }

    /// Plays the song showing, sets a loop over its opening second or so
    /// with "]", and pauses.
    @MainActor
    private func loopTheOpening(in app: XCUIApplication) {
        app.buttons["Play"].click()
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label MATCHES '0:0[1-3]' OR value MATCHES '0:0[1-3]'")
            ).firstMatch.waitForExistence(timeout: 5))
        app.typeKey("]", modifierFlags: [])
        app.buttons["Pause"].click()
    }

    /// In Save Loop as Section's sheet, opening, names the loop `name` and
    /// saves it.
    @MainActor
    private func saveTheLoop(as name: String, in app: XCUIApplication) {
        XCTAssertTrue(app.sheets.staticTexts["Save Loop as Section"].waitForExistence(timeout: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText(name)
        app.sheets.buttons["Save"].click()
    }

    /// The coach's dots, read as `count` of 5 clean in a row.
    @MainActor
    private func dots(_ count: Int, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["\(count) of 5 clean in a row"]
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
        XCTAssertTrue(dots(3, in: app).waitForExistence(timeout: 5))

        // Act: loop the chorus: its count from none
        app.loopSection("Chorus")
        let startsAgain = dots(0, in: app).waitForExistence(timeout: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: the chorus alone, counted from its first run
        XCTAssertTrue(startsAgain)
        XCTAssertTrue(app.staticTexts["Clean in a row: Chorus alone"].exists)
        XCTAssertTrue(dots(1, in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testMovingALoopToAnotherPassageStartsTheCountAgain() throws {
        // Arrange: three clean looping the opening of a long song at 120
        // BPM, whose bar is two seconds
        let app = loopingTheOpening(of: "Song Long 120")
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(dots(3, in: app).waitForExistence(timeout: 5))

        // Act: the loop's end, then its start, five beats later: past a bar
        for _ in 0..<5 { app.typeKey(.rightArrow, modifierFlags: [.option, .shift]) }
        for _ in 0..<5 { app.typeKey(.rightArrow, modifierFlags: .option) }
        let startsAgain = dots(0, in: app).waitForExistence(timeout: 5)
        for _ in 0..<2 { app.typeKey(.return, modifierFlags: []) }

        // Assert: two in a row over the passage it moved to, not five
        XCTAssertTrue(startsAgain)
        XCTAssertTrue(dots(2, in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Passed: 5 clean in a row."].exists)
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
        let app = loopingTheOpening(of: "Song 120")

        // Act
        app.buttons["Save Loop as Section…"].click()
        saveTheLoop(as: "Riff", in: app)

        // Assert: the count is the new section's, charted on its own line
        XCTAssertTrue(app.staticTexts["Clean in a row: Riff alone"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save Loop as Section…"].exists)
    }

    @MainActor
    func testALoopSavedAsASectionKeepsItsCount() throws {
        // Arrange: four clean over a loop that isn't a section
        let app = loopingTheOpening(of: "Song 120")
        for _ in 0..<4 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(dots(4, in: app).waitForExistence(timeout: 5))

        // Act: saved as Riff, by its key
        app.typeKey("s", modifierFlags: [.command, .option])
        saveTheLoop(as: "Riff", in: app)

        // Assert: counted as Riff's, the loop's four kept
        XCTAssertTrue(app.staticTexts["Clean in a row: Riff alone"].waitForExistence(timeout: 5))
        XCTAssertTrue(dots(4, in: app).exists)

        // Act: one more clean
        app.typeKey(.return, modifierFlags: [])

        // Assert: five in a row
        XCTAssertTrue(app.staticTexts["Passed: 5 clean in a row."].waitForExistence(timeout: 5))
    }

    @MainActor
    func testRunsOverALoopSavedAsASectionAreChartedAsItsRuns() throws {
        // Arrange: four clean at full speed over a loop that isn't a
        // section, saved as Riff, one more, and the session saved
        let app = loopingTheOpening(of: "Song 120")
        for _ in 0..<4 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(dots(4, in: app).waitForExistence(timeout: 5))
        app.typeKey("s", modifierFlags: [.command, .option])
        saveTheLoop(as: "Riff", in: app)
        XCTAssertTrue(app.staticTexts["Clean in a row: Riff alone"].waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(dots(5, in: app).waitForExistence(timeout: 5))
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: Riff's line, five in a row with the loop's four
        let title = "Best tempo for 5 clean in a row: Song 120 – Riff"
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10))
    }

    @MainActor
    func testALoopInAReviewIsntSaidToBeUncharted() throws {
        // Arrange: a session on Song B saved, then 15 minutes on Song A, on
        // to its review of Song B
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        app.startSession(song: "Song B")
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].waitForExistence(timeout: 10))
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        let review = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Step 4 of 5: Review'"))
        XCTAssertTrue(review.firstMatch.waitForExistence(timeout: 5))

        // Act
        loopTheOpening(in: app)

        // Assert: what the count is for, with no word of a chart, which a
        // review's runs are never on
        XCTAssertTrue(app.staticTexts["Clean in a row: a loop"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save Loop as Section…"].exists)
    }

    @MainActor
    func testTheWholeSongInAStepOnAPartSaysSo() throws {
        // Arrange: a session on Song Parts' chorus, looped, its cold run
        // played
        let app = FixtureLibrary(songs: ["Song Parts"]).launch()
        app.chooseSong("Song Parts, Chorus")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clear Loop"].waitForExistence(timeout: 15))
        app.buttons["It Was Clean"].click()
        XCTAssertTrue(app.staticTexts["Clean in a row"].waitForExistence(timeout: 5))

        // Act
        app.buttons["Clear Loop"].click()

        // Assert: the count is the whole song's, charted as the song's
        XCTAssertTrue(
            app.staticTexts["Clean in a row: the whole song"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testOncePassedTheHeadingStillSaysWhatItCounts() throws {
        // Arrange: Song Parts 120's cold run, then five clean of the whole
        // song
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["Passed: 5 clean in a row."].waitForExistence(timeout: 5))

        // Act
        app.loopSection("Chorus")

        // Assert: passed, and what the dots count now
        XCTAssertTrue(app.staticTexts["Clean in a row: Chorus alone"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Passed: 5 clean in a row."].exists)
        XCTAssertTrue(dots(0, in: app).exists)
    }
}
