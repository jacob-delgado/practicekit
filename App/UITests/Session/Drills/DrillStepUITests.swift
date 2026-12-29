import XCTest

/// Drills, with a song or without: a session can be only drills, and each
/// drill step shows its own screen.
final class DrillStepUITests: UITestCase {
    @MainActor
    func testFiveMinutesOnAScaleAloneIsThatScale() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act: no song, only the scale
        app.startSession(song: nil, drills: ["Scale"])

        // Assert: the one step is the scale, with Finish and Save at hand
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].appears(within: 5))
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Finish and Save"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testASessionOfDrillsAloneHasNoColdRunToReport() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])

        // Act
        app.finishSession()

        // Assert
        XCTAssertTrue(app.sheets.staticTexts["Most clean in a row"].exists)
        XCTAssertFalse(app.sheets.staticTexts["Cold run"].exists)
    }

    @MainActor
    func testTheScalesDotsShowFingersNotesOrDegrees() throws {
        // Arrange: the path's first scale
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].appears(within: 5))

        // Act
        app.radioButtons["Degrees"].click()

        // Assert: the board says what its dots show
        let board = app.images.matching(
            NSPredicate(format: "label BEGINSWITH 'Fretboard: A minor pentatonic'")
        ).firstMatch
        XCTAssertTrue(board.label.contains("showing degrees"), board.label)
    }

    @MainActor
    func testTheKeyOfAClosedBoxSaysItsFadedOpenStringsArentPlayed() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act: the path's first scale, box 1 at the fifth fret, the open
        // strings faded at the nut
        app.startSession(song: nil, drills: ["Scale"])

        // Assert: their faded rings are in the key, as not played here,
        // and no open string is listed as played; its fingers' numbers
        // are said not to be degrees
        let key = app.staticTexts
            .matching(NSPredicate(format: "value BEGINSWITH 'Marks:'")).firstMatch
        XCTAssertTrue(key.appears(within: 5))
        let marks = key.value as? String ?? ""
        XCTAssertTrue(
            marks.contains("Numbers in the dots are fingers, not scale degrees: 1 index"), marks)
        XCTAssertTrue(
            marks.contains(
                "Faded: the scale elsewhere on the neck, not played here; one left of the nut is an open string"
            ),
            marks)
        XCTAssertFalse(marks.contains("Open string, played without fretting"), marks)
    }

    @MainActor
    func testHearingTheScaleTakesTheClickAndGivesItBack() throws {
        // Arrange: the scale step, its click started at the step's tempo
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))

        // Act: hear it, then stop it
        app.buttons["Hear A Minor Pentatonic"].click()
        let stop = app.buttons["Stop the Scale"].appears(within: 5)
        let clickHandedOver = bar.buttons["Start the Click"].appears(within: 5)
        app.buttons["Stop the Scale"].click()

        // Assert: one click at a time, and the bar's is back
        XCTAssertTrue(stop)
        XCTAssertTrue(clickHandedOver)
        XCTAssertTrue(app.buttons["Hear A Minor Pentatonic"].appears(within: 5))
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))
    }

    /// The scale's sound that can't reach the speakers stops, saying so,
    /// and gives the click it took back. Its output failing to start is
    /// the hook's (`UITestLibrary.soundUnavailable`). The only check of the
    /// give-back's glue (`ScaleListener.couldNotReachTheSpeakers()`, into
    /// `StepSound.handover(to:)`, whose rule `StepSoundTests` pins).
    @MainActor
    func testTheScaleThatCantReachTheSpeakersSaysSoAndGivesTheClickBack() throws {
        // Arrange: the scale step, its click started at the step's tempo
        var library = FixtureLibrary(songs: ["Song A"])
        library.soundUnavailable = true
        let app = library.launch()
        app.startSession(song: nil, drills: ["Scale"])
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5), "the step's click running")

        // Act: hear it
        app.buttons["Hear A Minor Pentatonic"].click()

        // Assert: stopped, saying why, the bar's click back
        let said = app.staticTexts[
            "PracticeKit could not reach your speakers or headphones. "
                + "Check Sound settings, then try again."]
        XCTAssertTrue(said.appears(within: 5), "says why the scale stopped")
        XCTAssertTrue(app.buttons["Hear A Minor Pentatonic"].exists, "stopped")
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5), "the click given back")
    }

    @MainActor
    func testRemovingTheSongLeavesDrillsAndTakesItsChanges() throws {
        // Arrange: Song A and its chord changes
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["10 min"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Your 10-minute plan"].appears(within: 5))

        // Act
        app.buttons["Remove Song"].click()

        // Assert: no song, no changes, so nothing to plan yet
        XCTAssertTrue(
            app.buttons["Song to work on today: none chosen"].appears(within: 5))
        XCTAssertFalse(app.staticTexts["Your 10-minute plan"].exists)
        XCTAssertFalse(app.toolbars.buttons["Start Session"].isEnabled)
    }

    @MainActor
    func testTheWarmUpShowsTodaysExerciseAndPassesTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("15 min", song: nil, drills: ["Warm-up"])

        // Act: tune, then the warm-up
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert
        let note = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH 'Not a speed test' OR value BEGINSWITH 'No click today'"))
        XCTAssertTrue(note.firstMatch.appears(within: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "warm-up"
        add(screenshot)
        try app.auditAccessibility()
    }

    @MainActor
    func testChordChangesAreEnteredChosenAndDrilled() throws {
        // Arrange: a 15-minute session on Song A, at its chord changes step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("15 min", drills: ["Chord changes"])
        // Tune, hear it first and the cold run, then the changes, before
        // the song
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Add Chords…"].appears(within: 5))

        // Act: Add Chords… opened
        app.buttons["Add Chords…"].click()

        // Assert: its popover passes the audit while open
        let field = app.popovers.textFields.firstMatch
        XCTAssertTrue(field.appears(within: 5))
        try app.auditAccessibility()

        // Act: enter the chords
        field.click()
        app.typeText("G D Em C\r")

        // Assert
        XCTAssertTrue(app.staticTexts["Chords: G D Em C"].appears(within: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "chord-shapes"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()

        // Act: drill G to D for a minute (two seconds under test)
        app.radioButtons["2. Practice Changes"].click()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'G to D'")).firstMatch.click()
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(
            app.staticTexts["Time's up. How many clean changes?"].appears(within: 10))
        app.buttons["More Clean Changes"].click()
        app.buttons["Save"].click()

        // Assert
        let saved = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Saved: 1 clean change.'"))
        XCTAssertTrue(saved.firstMatch.appears(within: 5))
        try app.auditAccessibility()
    }
}
