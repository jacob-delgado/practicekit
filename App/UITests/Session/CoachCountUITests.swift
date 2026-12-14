import XCTest

/// The coach's count of clean in a row as the song plays over a loop or a
/// section: what the heading says it counts, when the count starts again,
/// and a loop saved as a section, its runs taken along.
final class CoachCountUITests: UITestCase {
    /// A session on `song`: its cold run, then a loop over its opening
    /// second or so, set with "]" as it plays, and the song paused.
    @MainActor
    private func loopingTheOpening(of song: String) -> XCUIApplication {
        let app = FixtureLibrary(songs: [song]).launch()
        app.startSession(song: song)
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        loopTheOpening(in: app)
        XCTAssertTrue(
            app.staticTexts["Clean in a row: a loop, which Progress doesn't show"].appears(
                within: 5))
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
            ).firstMatch.appears(within: 5))
        app.typeKey("]", modifierFlags: [])
        app.buttons["Pause"].click()
    }

    /// In Save Loop as Section's sheet, opening, names the loop `name` and
    /// saves it.
    @MainActor
    private func saveTheLoop(as name: String, in app: XCUIApplication) {
        XCTAssertTrue(app.sheets.staticTexts["Save Loop as Section"].appears(within: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText(name)
        app.sheets.buttons["Save"].click()
    }

    /// The coach's dots, read as `count` clean in a row and what is left
    /// of 5.
    @MainActor
    private func dots(_ count: Int, in app: XCUIApplication) -> XCUIElement {
        let read =
            switch count {
            case 0: "5 clean in a row to go"
            case 5...: "\(count) clean in a row"
            default: "\(count) clean in a row, \(5 - count) to go"
            }
        return app.descendants(matching: .any)[read]
    }

    /// Chooses each of `items` from the Playback menu in turn. By the
    /// menu, not by key: a synthesized Option can stay down for the
    /// Return after it, which then isn't Clean.
    @MainActor
    private func choose(_ items: [String], fromThePlaybackMenuIn app: XCUIApplication) {
        for item in items {
            app.menuBars.menuBarItems["Playback"].click()
            app.menuBars.menuItems[item].click()
        }
    }

    /// The text `element` shows: its value, or its label, as macOS reports
    /// either.
    @MainActor
    private static func shownText(of element: XCUIElement) -> String {
        (element.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? element.label
    }

    @MainActor
    func testLoopingASectionStartsTheCountAgainAndSaysWhatItCountsFor() throws {
        // Arrange: Song Parts 120's cold run, then three clean of the whole
        // song
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(dots(3, in: app).appears(within: 5))

        // Act: loop the chorus: its count from none
        app.loopSection("Chorus")
        let startsAgain = dots(0, in: app).appears(within: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: the chorus alone, counted from its first run
        XCTAssertTrue(startsAgain)
        XCTAssertTrue(app.staticTexts["Clean in a row: Chorus alone"].exists)
        XCTAssertTrue(dots(1, in: app).appears(within: 5))
    }

    /// The only check that the player gives a loop a bar of the song as
    /// leeway (`PlayerModel.loopCovers`, `barSeconds`): its end moved
    /// three beats, under a bar, stays the same passage, and its edges
    /// moved five, past a bar, start the count again. The rule is pinned by
    /// `PlayedStretchTests.aLoopNudgedByABeatIsTheSamePassage`,
    /// `PlayedStretchTests.aLoopMovedABarOrMoreIsAnotherPassage` and
    /// `RepCoachTests.aLoopMovedToAnotherPassageStartsTheCountAgain`.
    /// Along the way, five clean on the loop don't pass the song, and the
    /// coach says what comes next, the line for a passage held five clean
    /// in a row (`SessionModel.heldPassageLine`).
    @MainActor
    func testMovingALoopToAnotherPassageStartsTheCountAgain() throws {
        // Arrange: the cold run, then a loop over the opening of a long
        // song at 120 BPM, whose bar is two seconds
        let app = loopingTheOpening(of: "Song Long 120")

        // Act: five clean on the loop
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }

        // Assert: the dots fill, but only the whole song passes the step;
        // the coach says what comes next
        XCTAssertTrue(dots(5, in: app).appears(within: 10))
        let next = app.staticTexts.matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH %@ AND label CONTAINS %@) OR (value BEGINSWITH %@ AND value CONTAINS %@)",
                "5 clean in a row on the loop",
                "Widen it a bar each side, then play the whole song",
                "5 clean in a row on the loop", "Widen it a bar each side, then play the whole song"
            )
        ).firstMatch
        XCTAssertTrue(next.appears(within: 5))
        XCTAssertFalse(
            app.staticTexts["Passed: 5 clean in a row."].exists,
            "five on a loop don't pass the song")

        // Act: the loop's end three beats later, a second and a half, still
        // within a bar
        let range = app.staticTexts.matching(NSPredicate.text(beginning: "Loop 0:")).firstMatch
        let before = Self.shownText(of: range)
        choose(Array(repeating: "Loop End Later", count: 3), fromThePlaybackMenuIn: app)

        // Assert: the loop moved, and is the same passage: its five kept
        XCTAssertTrue(
            range.satisfies(within: 5) { Self.shownText(of: $0) != before },
            "the loop's end three beats later")
        XCTAssertTrue(dots(5, in: app).stays(for: 1), "a loop moved within a bar keeps its count")

        // Act: its end two beats later still, then its start five: past a
        // bar from where it was counted
        choose(
            Array(repeating: "Loop End Later", count: 2)
                + Array(repeating: "Loop Start Later", count: 5),
            fromThePlaybackMenuIn: app)
        let startsAgain = dots(0, in: app).appears(within: 5)
        app.typeKey(.return, modifierFlags: [])
        let first = dots(1, in: app).appears(within: 10)
        app.typeKey(.return, modifierFlags: [])

        // Assert: two in a row over the passage it moved to, not seven
        XCTAssertTrue(startsAgain)
        XCTAssertTrue(first)
        XCTAssertTrue(dots(2, in: app).appears(within: 10))
        XCTAssertFalse(
            app.staticTexts["Passed: 5 clean in a row."].exists,
            "two on another passage don't pass the song")
    }

    /// Beside the Steps column the player is narrow; its loop row once
    /// squeezed Clear Loop to a sliver a click missed.
    @MainActor
    func testThePlayersClearLoopKeepsItsWidthInASession() throws {
        // Arrange: Song Parts 120's cold run played, its chorus looped
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        app.loopSection("Chorus")
        let clear = app.buttons["Clear Loop"]
        XCTAssertTrue(clear.appears(within: 5))

        // Act
        let width = clear.frame.width
        clear.click()

        // Assert: a button's width, and the click lands on it
        XCTAssertGreaterThanOrEqual(width, 60)
        XCTAssertTrue(clear.disappears(within: 5))
    }

    /// Along the way, the coach's Clear Loop, beside its warning, clears
    /// the loop.
    @MainActor
    func testAColdRunDueWithALoopOnSaysToClearIt() throws {
        // Arrange: Song Parts 120's cold run due
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))

        // Act: the chorus looped
        app.loopSection("Chorus")

        // Assert: warned, audited
        let warning = "Today's cold run is the whole song: clear the loop first."
        XCTAssertTrue(app.staticTexts[warning].appears(within: 5))
        try app.auditAccessibility()

        // Act: the coach's Clear Loop, beside its warning
        app.groups["Steps"].buttons["Clear Loop"].click()

        // Assert: no loop, and no warning
        XCTAssertTrue(app.staticTexts[warning].disappears(within: 5))
        XCTAssertFalse(app.buttons["Clear Loop"].exists)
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
        XCTAssertTrue(app.staticTexts["Clean in a row: Riff alone"].appears(within: 5))
        XCTAssertFalse(app.buttons["Save Loop as Section…"].exists)
    }

    @MainActor
    func testALoopSavedAsASectionKeepsItsCount() throws {
        // Arrange: four clean over a loop that isn't a section
        let app = loopingTheOpening(of: "Song 120")
        for _ in 0..<4 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(dots(4, in: app).appears(within: 5))

        // Act: saved as Riff, by its key
        app.typeKey("s", modifierFlags: [.command, .option])
        saveTheLoop(as: "Riff", in: app)

        // Assert: counted as Riff's, the loop's four kept
        XCTAssertTrue(app.staticTexts["Clean in a row: Riff alone"].appears(within: 5))
        XCTAssertTrue(dots(4, in: app).exists)

        // Act: one more clean
        app.typeKey(.return, modifierFlags: [])

        // Assert: five in a row, though Riff alone doesn't pass the song
        XCTAssertTrue(dots(5, in: app).appears(within: 5))
        XCTAssertFalse(app.staticTexts["Passed: 5 clean in a row."].exists)
    }

    @MainActor
    func testRunsOverALoopSavedAsASectionAreChartedAsItsRuns() throws {
        // Arrange: four clean at full speed over a loop that isn't a
        // section, saved as Riff, one more, and the session saved
        let app = loopingTheOpening(of: "Song 120")
        for _ in 0..<4 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(dots(4, in: app).appears(within: 5))
        app.typeKey("s", modifierFlags: [.command, .option])
        saveTheLoop(as: "Riff", in: app)
        XCTAssertTrue(app.staticTexts["Clean in a row: Riff alone"].appears(within: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(dots(5, in: app).appears(within: 5))
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: Riff's line, five in a row with the loop's four
        let title = "Fastest 5 clean runs in a row: Song 120 – Riff"
        XCTAssertTrue(app.staticTexts[title].appears(within: 10))
    }

    @MainActor
    func testALoopInAReviewIsntSaidToBeUncharted() throws {
        // Arrange: a session on Song B saved, then 15 minutes on Song A, on
        // to its review of Song B, its run through played
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        app.startSession(song: "Song B")
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        let review = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Step 4 of 5: Play-through'"))
        XCTAssertTrue(review.firstMatch.appears(within: 5))
        // Its run through missed, but kept going: reps of a loop follow
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.buttons["Kept Going"])
        app.typeKey(.return, modifierFlags: [])

        // Act
        loopTheOpening(in: app)

        // Assert: what the count is for, with no word of a chart, which a
        // review's runs are never on
        XCTAssertTrue(app.staticTexts["Clean in a row: a loop"].appears(within: 5))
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
        XCTAssertTrue(app.buttons["Clear Loop"].appears(within: 15))
        let prompt =
            "Cold run first: play the Chorus of Song Parts once, before practicing it. "
            + "A miss is normal: it shows what to work on today."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", prompt, prompt)
            ).firstMatch.exists, "the cold run asked of the chorus")
        app.buttons["Clean"].click()
        XCTAssertTrue(app.staticTexts["Next: 5 clean in a row"].appears(within: 5))

        // Act: Clear Loop, by its key
        app.typeKey("\\", modifierFlags: [])

        // Assert: the count is the whole song's, charted as the song's
        XCTAssertTrue(
            app.staticTexts["Clean in a row: the whole song"].appears(within: 5))
    }

    @MainActor
    func testAPartsStepPassedOnTheWholeSongSaysTheTempoForNextTime() throws {
        // Arrange: a session on Song Parts 120's chorus, its cold run
        // played, the loop cleared
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.chooseSong("Song Parts 120, Chorus")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clear Loop"].appears(within: 15))
        app.buttons["Clean"].click()
        app.typeKey("\\", modifierFlags: [])
        XCTAssertTrue(
            app.staticTexts["Clean in a row: the whole song"].appears(within: 5))

        // Act: five clean of the whole song
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }

        // Assert: passed, with the tempo for next time
        XCTAssertTrue(app.staticTexts["Passed: 5 clean in a row."].appears(within: 5))
        let next = "Next time:"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", next, next)
            ).firstMatch.appears(within: 5))
    }

    @MainActor
    func testOncePassedTheHeadingStillSaysWhatItCounts() throws {
        // Arrange: Song Parts 120's cold run, then five clean of the whole
        // song
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["Passed: 5 clean in a row."].appears(within: 5))

        // Act
        app.loopSection("Chorus")

        // Assert: passed, and what the dots count now
        XCTAssertTrue(app.staticTexts["Clean in a row: Chorus alone"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["Passed: 5 clean in a row."].exists)
        XCTAssertTrue(dots(0, in: app).exists)
    }
}
