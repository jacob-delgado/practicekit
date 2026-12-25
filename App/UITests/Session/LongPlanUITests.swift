import XCTest

/// A plan past half an hour, split by breaks into stretches, each with a
/// job of its own.
final class LongPlanUITests: UITestCase {
    /// The plan's tile for the step titled `title`, as Today shows it:
    /// "Song, 9 minutes, Song A".
    @MainActor
    private func tile(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "\(title), "))
            .firstMatch
    }

    /// The app on Today with Song Parts 120 (a verse and a chorus
    /// marked) and 61 minutes chosen: three stretches.
    @MainActor
    private func launchToALongPlanWithAMiddleStretch() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.chooseSong("Song Parts 120")
        chooseSixtyOneMinutes(in: app)
        return app
    }

    /// Plans 61 minutes on Today: three stretches.
    @MainActor
    private func chooseSixtyOneMinutes(in app: XCUIApplication) {
        app.descendants(matching: .any)["60 min"].firstMatch.click()
        app.descendants(matching: .any)["Other"].firstMatch.click()
        let more = app.buttons["More Minutes"]
        XCTAssertTrue(more.appears(within: 5))
        more.click()
        XCTAssertTrue(app.staticTexts["Your 61-minute plan"].appears(within: 5))
    }

    /// Moves `steps` steps on, as the Session menu's Next Step does.
    @MainActor
    private func goOn(_ steps: Int, in app: XCUIApplication) {
        for _ in 0..<steps { app.typeKey(.rightArrow, modifierFlags: .command) }
    }

    @MainActor
    func testTheMiddleStretchTileSaysThePartMissedMost() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.chooseSong("Song Parts 120")

        // Act
        chooseSixtyOneMinutes(in: app)

        // Assert
        let tile = app.staticTexts.matching(
            NSPredicate(format: "value ENDSWITH %@", "Song Parts 120, the part missed most today"))
        XCTAssertTrue(tile.firstMatch.appears(within: 5))
    }

    @MainActor
    func testTheMiddleStretchWorksOnThePartMissedMostToday() throws {
        // Arrange: in the first stretch's song step, its cold run, then two
        // misses over the verse
        let app = launchToALongPlanWithAMiddleStretch()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
        goOn(2, in: app)
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        app.loopSection("Verse")
        for _ in 0..<2 { app.typeKey(.delete, modifierFlags: []) }

        // Act: past the break, to the middle stretch's song step
        goOn(2, in: app)

        // Assert: the verse, looped already, from the song's start, where
        // it is: no bar before it to come in from; the player's section
        // row naming it, though its loop lands a bar into the chorus, as
        // the chorus's loop does
        let line = app.staticTexts[
            "Work on the Verse: 2 misses there today, more than any other part."]
        XCTAssertTrue(line.appears(within: 10))
        XCTAssertTrue(
            app.staticTexts[
                "First run: play the Verse once, from the start. It counts toward 5 clean in a row."
            ].exists)
        XCTAssertFalse(app.buttons["Loop the Verse"].exists, "looped as the step began")
        XCTAssertTrue(
            sectionRow(naming: "Verse", in: app).appears(within: 5), "the section row on the verse")
        try app.auditAccessibility()
    }

    @MainActor
    func testChoosePartWorksOnAnotherPartForTheRestOfTheStep() throws {
        // Arrange: on the middle stretch's song step, nothing played today,
        // its cold run still due
        let app = launchToALongPlanWithAMiddleStretch()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
        goOn(4, in: app)
        let noneMissed = app.staticTexts[
            "After the cold run, choose the part that gave you trouble, or play the whole song."
        ]
        XCTAssertTrue(noneMissed.appears(within: 10), "the cold run first, then a part")

        // Act: open
        app.buttons["Choose Part…"].click()

        // Assert: the song's parts, each with where it starts, and the
        // whole song, as radio buttons
        let chorus = app.sheets.radioButtons.matching(
            NSPredicate(format: "label MATCHES %@", "Chorus \\([0-9]+:[0-9]{2}\\)")
        ).firstMatch
        XCTAssertTrue(chorus.appears(within: 5))
        XCTAssertTrue(app.sheets.radioButtons["The whole song"].exists)
        try app.auditAccessibility()

        // Act: choose the chorus, by Return
        chorus.click()
        app.typeKey(.return, modifierFlags: [])

        // Assert: worked on, and looped, the player's section row naming
        // the chorus, not the part its lead-in passes through
        XCTAssertTrue(
            app.staticTexts["Work on the Chorus, as you chose."].appears(within: 5))
        XCTAssertTrue(app.buttons["Clear Loop"].exists)
        XCTAssertTrue(
            sectionRow(naming: "Chorus", in: app).appears(within: 5),
            "the section row on the chorus")
    }

    /// While the song can't play, the step on the part missed most asks
    /// for nothing: no part to work on, no loop and no Choose Part, as
    /// Clean and Miss take no run. The only check that the part missed
    /// most reads `SessionModel.asksForRuns`.
    @MainActor
    func testThePartMissedMostAsksForNothingWhileTheSongCantPlay() throws {
        // Arrange: on the middle stretch's song step, its cold run still
        // due, then a part to choose
        let app = launchToALongPlanWithAMiddleStretch()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10),
            "the session started")
        goOn(4, in: app)
        let noneMissed = app.staticTexts[
            "After the cold run, choose the part that gave you trouble, or play the whole song."
        ]
        XCTAssertTrue(noneMissed.appears(within: 10), "the cold run first, then a part")
        XCTAssertTrue(app.buttons["Choose Part…"].exists, "a part to choose")

        // Act: the song's separated tracks deleted
        app.deleteTracksInSettings(of: "Song Parts 120")

        // Assert
        XCTAssertTrue(app.buttons["Import Again…"].appears(within: 10), "the song can't play")
        XCTAssertFalse(noneMissed.exists, "no part asked for while the song can't play")
        XCTAssertFalse(app.buttons["Choose Part…"].exists, "no part to choose")
        try app.auditAccessibility()
    }

    /// The player's section row's name, where it names `section`.
    @MainActor
    private func sectionRow(naming section: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["Section"].staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", section, section)
        ).firstMatch
    }

    @MainActor
    func testAnHoursPlanPutsTheSongBackTogetherInItsLastStretch() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")

        // Act
        app.descendants(matching: .any)["60 min"].firstMatch.click()

        // Assert: the second stretch plays the whole song through
        XCTAssertTrue(app.staticTexts["Your 1-hour plan"].appears(within: 5))
        let together = tile("Put it back together", in: app)
        XCTAssertTrue(together.appears(within: 5))
        XCTAssertTrue((together.value as? String)?.hasSuffix("Song A, start to finish") == true)
    }

    @MainActor
    func testAnHoursPlanRecallsTheScaleInItsLastStretch() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")
        app.chooseDrill("Scale")

        // Act
        app.descendants(matching: .any)["60 min"].firstMatch.click()

        // Assert: the second stretch plays the same scale another way
        let recall = app.staticTexts.matching(
            NSPredicate(format: "value ENDSWITH %@", "box 1: from memory, then phrases")
        ).firstMatch
        XCTAssertTrue(recall.appears(within: 5))
    }

    @MainActor
    func testALongDaysLastScaleStepIsPlayedFromMemoryFirst() throws {
        // Arrange: an hour on Song A and the path's scale, on to the last
        // stretch's scale step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("60 min", drills: ["Scale"])
        let recall = app.staticTexts["From memory, then phrases"]
        for _ in 0..<12 where !recall.exists {
            app.typeKey(.rightArrow, modifierFlags: .command)
            _ = recall.appears(within: 2)
        }
        XCTAssertTrue(recall.appears(within: 5))
        XCTAssertTrue(app.staticTexts["From memory: A minor pentatonic, box 1"].exists)

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert: judged, then the shape shown for the phrases, the same
        // scale's, with no other to choose
        XCTAssertTrue(app.staticTexts["Clean from memory."].appears(within: 5))
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].exists)
        XCTAssertFalse(app.buttons["Choose Scale…"].exists)
        try app.auditAccessibility()
    }
}
