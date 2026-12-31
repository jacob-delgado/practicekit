import XCTest

/// The coach's count of clean in a row as the song plays over a loop or a
/// section: what the heading says it counts, when the count starts again,
/// and a loop saved as a section, its runs taken along.
final class CoachCountUITests: UITestCase {
    /// A session on `song`, launched as `launched`: its cold run, then a
    /// loop over its opening second or so, set with "]" as it plays, and
    /// the song paused.
    @MainActor
    private func loopingTheOpening(
        of song: String, in launched: XCUIApplication = XCUIApplication()
    ) -> XCUIApplication {
        let app = FixtureLibrary(songs: [song]).launch(launched)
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

    /// Along the way, once the step has passed, the pass stays said and
    /// the heading still says what the dots count.
    @MainActor
    func testLoopingASectionStartsTheCountAgainAndSaysWhatItCountsFor() throws {
        // Arrange: Song Parts 120's cold run, then five clean of the whole
        // song, which pass the step
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession(song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["Passed: 5 clean in a row."].appears(within: 5))
        XCTAssertTrue(dots(5, in: app).exists, "five in a row over the whole song")

        // Act: loop the chorus
        app.loopSection("Chorus")

        // Assert: its count from none, the chorus alone; still passed
        XCTAssertTrue(dots(0, in: app).appears(within: 5))
        XCTAssertTrue(app.staticTexts["Clean in a row: Chorus alone"].appears(within: 5))
        XCTAssertTrue(
            app.staticTexts["Passed: 5 clean in a row."].exists,
            "the step's pass still said, with a section looped")

        // Act: a clean run of it
        app.typeKey(.return, modifierFlags: [])

        // Assert: the chorus alone, counted from its first run
        XCTAssertTrue(dots(1, in: app).appears(within: 5))
        XCTAssertTrue(
            app.staticTexts["Clean in a row: Chorus alone"].exists,
            "the heading still the chorus's after its run")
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

    /// The only check of the coach's Save Loop as Section… and of the
    /// session carrying the loop's runs over as the section's, into the
    /// journal (`SessionModel.carryRuns`). The count carried over is
    /// pinned by `RepCoachTests.aLoopSavedAsASectionCarriesItsRunsOver`
    /// and `SessionRunCountTests.aLoopSavedAsASectionCarriesTheStepsRunsOver`.
    /// Along the way, the count is the new section's, its four kept, and
    /// five on Riff alone don't pass the song.
    @MainActor
    func testRunsOverALoopSavedAsASectionAreChartedAsItsRuns() throws {
        // Arrange: four clean at full speed over a loop that isn't a
        // section, the coach offering to save it
        let app = loopingTheOpening(of: "Song 120")
        for _ in 0..<4 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(dots(4, in: app).appears(within: 5))
        let save = app.buttons["Save Loop as Section…"]
        XCTAssertTrue(save.exists, "the coach offers to save a loop that isn't a section")

        // Act: saved as Riff, from the coach
        save.click()
        saveTheLoop(as: "Riff", in: app)

        // Assert: counted as Riff's, the loop's four kept, and saved
        XCTAssertTrue(app.staticTexts["Clean in a row: Riff alone"].appears(within: 5))
        XCTAssertTrue(dots(4, in: app).exists, "the loop's four kept as Riff's")
        XCTAssertFalse(save.exists, "no offer to save a loop that is a section now")

        // Act: one more clean
        app.typeKey(.return, modifierFlags: [])

        // Assert: five in a row, though Riff alone doesn't pass the song
        XCTAssertTrue(dots(5, in: app).appears(within: 5))
        XCTAssertFalse(
            app.staticTexts["Passed: 5 clean in a row."].exists,
            "five on Riff alone don't pass the song")

        // Act: the session saved, then Progress
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: Riff's line, five in a row with the loop's four
        let title = "Fastest 5 clean runs in a row: Song 120 – Riff"
        XCTAssertTrue(app.staticTexts[title].appears(within: 10))
    }

    /// The only check that a part's step passed on runs of the whole
    /// song reads its tempo for next time from the journal
    /// (`SessionModel.noteLadder()`); where the pass held is pinned by
    /// `TempoForNextTimeTests.aPartsStepPassedOnTheWholeSongStepsFromTheWholeSongsLine`,
    /// and the words along the way by `ColdRunPromptTests` and
    /// `CountHeadingTests`. Along the way: the cold run asks for the
    /// chorus, from the bar before, where the step's loop comes into it,
    /// and says to come back in within it on losing your place, the count
    /// comes next after it, and, the loop cleared, counts for the whole
    /// song.
    @MainActor
    func testAPartsStepPassedOnTheWholeSongSaysTheTempoForNextTime() throws {
        // Act: a session started on Song Parts 120's chorus, looped
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.chooseSong("Song Parts 120, Chorus")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clear Loop"].appears(within: 15), "the chorus looped")

        // Assert: looped from the bar before it, at the song's start; the
        // cold run asked of the chorus from there, and where to come back
        // in within it
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate.text(beginning: "Loop 0:00.0–")).firstMatch
                .exists, "the chorus looped from the bar before it")
        let prompt =
            "Cold run first: before practicing the Chorus of Song Parts 120, play it once, from "
            + "the bar before. A miss is normal: it shows what to work on today."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", prompt, prompt)
            ).firstMatch.exists, "the cold run asked of the chorus")
        let lost =
            "Lost your place? Keep going: come back in at the next line of the Chorus, then mark "
            + "it a miss."
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", lost, lost))
                .firstMatch.exists, "where to come back in, within the chorus")

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: the count next
        XCTAssertTrue(
            app.staticTexts["Next: 5 clean in a row"].appears(within: 5), "the count next")

        // Act: Clear Loop, by its key
        app.typeKey("\\", modifierFlags: [])

        // Assert: the count is the whole song's
        XCTAssertTrue(
            app.staticTexts["Clean in a row: the whole song"].appears(within: 5),
            "the count the whole song's")

        // Act: five clean of the whole song
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }

        // Assert: passed, with the tempo for next time
        XCTAssertTrue(
            app.staticTexts["Passed: 5 clean in a row."].appears(within: 5), "passed")
        let next = "Next time:"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", next, next)
            ).firstMatch.appears(within: 5), "next time's tempo")
    }

    /// The only check of the button beside a part's way back out once its
    /// step passes (`CoachView`'s count, `SessionModel.wayOutLoop`), whose
    /// stretch and title `PartInContextTests` pins: a hard bar saved
    /// inside the chorus, passed, offers Loop All of Chorus at the tempo
    /// it passed at, which loops the chorus from the bar before it to the
    /// song's end, the bar after, and is gone once it does.
    @MainActor
    func testAPartPassedInsideASectionLoopsAllOfIt() throws {
        // Arrange: a session on Song Parts Nested 120's hard bar, inside
        // its chorus, looped, its cold run played
        let app = FixtureLibrary(songs: ["Song Parts Nested 120"]).launch()
        app.chooseSong("Song Parts Nested 120, Hard bar")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clear Loop"].appears(within: 15), "the hard bar looped")
        app.buttons["Clean"].click()
        XCTAssertTrue(
            app.staticTexts["Next: 5 clean in a row"].appears(within: 5), "the count next")

        // Act: five clean of the hard bar
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }

        // Assert: passed, and the chorus's loop offered beside it
        XCTAssertTrue(
            app.staticTexts["Passed: 5 clean in a row."].appears(within: 5), "passed")
        let loopAll = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Loop All of Chorus at ")
        ).firstMatch
        XCTAssertTrue(loopAll.appears(within: 5), "the chorus's loop offered")

        // Act
        loopAll.click()

        // Assert: the chorus looped, and the button gone
        XCTAssertTrue(loopAll.disappears(within: 5), "gone once the chorus loops")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate.text(beginning: "Loop 0:00.0–0:04.0"))
                .firstMatch.appears(within: 5), "the chorus looped from the bar before it")
    }
}

/// A loop's runs that failed to be marked as the section it was saved
/// as, a write a span of days, are marked by Try Again or at Quit, though
/// the session that began the marking has ended.
extension CoachCountUITests {
    private static let notMarked = "Couldn't save your runs as Riff's"
    private static let riffsLine = "Fastest 5 clean runs in a row: Song 120 – Riff"

    /// Five clean over a loop of Song 120's opening, the first four before
    /// it was saved as Riff, whose marking as Riff's failed
    /// (`PRACTICEKIT_UI_TEST_LOOP_MARKING`), and the session finished.
    @MainActor
    private func sessionWithRiffsRunsNotMarked(
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIApplication {
        let launched = XCUIApplication()
        launched.launchEnvironment["PRACTICEKIT_UI_TEST_LOOP_MARKING"] = "fails"
        let app = loopingTheOpening(of: "Song 120", in: launched)
        for _ in 0..<4 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(dots(4, in: app).appears(within: 5), "four clean", file: file, line: line)
        app.buttons["Save Loop as Section…"].click()
        saveTheLoop(as: "Riff", in: app)
        XCTAssertTrue(
            app.staticTexts["Clean in a row: Riff alone"].appears(within: 5), "saved as Riff",
            file: file, line: line)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(dots(5, in: app).appears(within: 5), "five clean", file: file, line: line)
        XCTAssertTrue(
            notMarked(in: app).appears(within: 10), "the marking's failure said", file: file,
            line: line)
        app.finishSession()
        app.sheets.buttons["Done"].click()
        return app
    }

    @MainActor
    private func notMarked(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["Library problem"].staticTexts
            .matching(.text(beginning: Self.notMarked)).firstMatch
    }

    /// The only check that the banner's Try Again marks a loop's runs as
    /// its section's once the session that began the marking has ended
    /// (`SessionModel.markRuns`, whose retry holds the journal, never the
    /// session); a marking tried again marking every span is pinned by
    /// `LoopSavedAsSectionTests.aMarkingTriedAgainAfterFailingPartWayMarksEverySpan`.
    /// It passes with a retry through the session's model too: SwiftUI
    /// keeps an ended session's model for as long as it likes (its menu
    /// items, alerts and focused value still held it a minute after the
    /// summary closed, and after its window closed, 2026-12-30), and no
    /// flow here makes it let go.
    @MainActor
    func testRunsNotMarkedAreMarkedByTryAgainAfterTheSession() throws {
        // Arrange
        let app = sessionWithRiffsRunsNotMarked()

        // Act
        app.descendants(matching: .any)["Library problem"].buttons["Try Again"].click()

        // Assert: said no more, and Riff's line holds the loop's four
        XCTAssertTrue(notMarked(in: app).disappears(within: 10), "the failure said no more")
        app.outlines["Songs"].staticTexts["Progress"].click()
        XCTAssertTrue(app.staticTexts[Self.riffsLine].appears(within: 10), "Riff's five")
    }

    /// The only check that Quit tries a marking that failed again and
    /// waits for it to end before it asks (`QuitSaves`, through the
    /// journal's `longWritesEnded`): marked, nothing is asked, and Riff's
    /// line holds the loop's runs as the app opens again. Leaving
    /// beginning it is pinned by
    /// `QuitProblemsTests.leavingBeginsASaveBegunAgainAndLosesNothingOnceItWorks`.
    @MainActor
    func testQuitMarksRunsNotMarkedThenQuitsUnasked() throws {
        // Arrange
        let app = sessionWithRiffsRunsNotMarked()

        // Act: Quit
        app.typeKey("q", modifierFlags: .command)

        // Assert: quit, unasked
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "quit unasked")

        // Act: open it again, on Progress
        app.relaunch()
        let progress = app.outlines["Songs"].staticTexts["Progress"]
        XCTAssertTrue(progress.appears(within: 10), "the library open again")
        progress.click()

        // Assert: Riff's line holds the loop's four
        XCTAssertTrue(app.staticTexts[Self.riffsLine].appears(within: 10), "Riff's five")
    }
}
