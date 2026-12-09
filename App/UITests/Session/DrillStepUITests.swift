import XCTest

/// Drills, with a song or without: a session can be only drills, and each
/// drill step shows its own screen.
final class DrillStepUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testFiveMinutesOnAScaleAloneIsThatScale() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act: no song, only the scale
        app.startSession(song: nil, drills: ["Scale"])

        // Assert: the one step is the scale, with Finish and Save at hand
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].waitForExistence(timeout: 5))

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
        // and no open string is listed as played
        let key = app.staticTexts
            .matching(NSPredicate(format: "value BEGINSWITH 'Marks:'")).firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        let marks = key.value as? String ?? ""
        XCTAssertTrue(
            marks.contains("Faded ring: an open string in another position, not played here"),
            marks)
        XCTAssertFalse(marks.contains("Open string, played without fretting"), marks)
    }

    @MainActor
    func testHearingTheScaleTakesTheClickAndGivesItBack() throws {
        // Arrange: the scale step, its click started at the step's tempo
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Stop the Click"].waitForExistence(timeout: 5))

        // Act: hear it, then stop it
        app.buttons["Hear A Minor Pentatonic"].click()
        let stop = app.buttons["Stop the Scale"].waitForExistence(timeout: 5)
        let clickHandedOver = bar.buttons["Start the Click"].waitForExistence(timeout: 5)
        app.buttons["Stop the Scale"].click()

        // Assert: one click at a time, and the bar's is back
        XCTAssertTrue(stop)
        XCTAssertTrue(clickHandedOver)
        XCTAssertTrue(app.buttons["Hear A Minor Pentatonic"].waitForExistence(timeout: 5))
        XCTAssertTrue(bar.buttons["Stop the Click"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testRemovingTheSongLeavesDrillsAndTakesItsChanges() throws {
        // Arrange: Song A and its chord changes
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["10 min"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Your 10-minute plan"].waitForExistence(timeout: 5))

        // Act
        app.buttons["Remove Song"].click()

        // Assert: no song, no changes, so nothing to plan yet
        XCTAssertTrue(
            app.buttons["Song to work on today: none chosen"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(note.firstMatch.waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "warm-up"
        add(screenshot)
        try app.auditAccessibility()
    }

    @MainActor
    func testTheCoachPassesTheScalesGatePartByPart() throws {
        // Arrange: the scale step, its first part at 80 BPM
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].waitForExistence(timeout: 5))
        let first = app.descendants(matching: .any)[
            "Now: Up and down, one note per click at 80 BPM. 0 of 5 clean."]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "scale"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()

        // Act: five clean runs
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }

        // Assert: the first part passed; the next, and the click, at 60
        let second = app.descendants(matching: .any)[
            "Now: Up and down, two notes per click at 60 BPM. 0 of 5 clean."]
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Click: 60 BPM"].exists)

        // Act: five more for it, then five with eyes closed
        for _ in 0..<10 { app.typeKey(.return, modifierFlags: []) }

        // Assert
        let passed = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'You passed A minor pentatonic'"))
        XCTAssertTrue(passed.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testIKnowThisOnePassesTheScaleAndCanBeUndone() throws {
        // Arrange: the scale step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        let know = app.buttons["I Know This One"]
        XCTAssertTrue(know.waitForExistence(timeout: 5))
        let passed = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'You passed A minor pentatonic'")
        ).firstMatch

        // Act: I know this one
        know.click()

        // Assert: passed, with Undo at hand
        XCTAssertTrue(passed.waitForExistence(timeout: 5))
        try app.auditAccessibility()

        // Act: Undo
        app.buttons["Undo"].click()

        // Assert: the gate as it was
        XCTAssertTrue(know.waitForExistence(timeout: 5))

        // Act: again, then Edit › Undo
        know.click()
        XCTAssertTrue(passed.waitForExistence(timeout: 5))
        app.typeKey("z", modifierFlags: .command)

        // Assert
        XCTAssertTrue(know.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAPassedScaleSaysWhenPassedScalesComeBack() throws {
        // Arrange: the scale step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        let know = app.buttons["I Know This One"]
        XCTAssertTrue(know.waitForExistence(timeout: 5))

        // Act
        know.click()

        // Assert: the next scale, and the weekly review that brings this one back
        let after = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH 'Next time: ' AND value CONTAINS %@",
                "this step is a minute's review instead, of the passed scale you played longest ago"
            ))
        XCTAssertTrue(after.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testWithEveryScalePassedTheStepOffersOneToReview() throws {
        // Arrange: every scale on the path passed
        var library = FixtureLibrary(songs: ["Song A"])
        library.everyScalePassed = true
        let app = library.launch()
        let review = app.staticTexts[
            "Review: play it up and down for one minute, relaxed and even."]

        // Act
        app.startSession(song: nil, drills: ["Scale"])

        // Assert: said, with what to do next
        let done = app.staticTexts["Every scale on the path is passed."]
        if !done.waitForExistence(timeout: 5), review.exists {
            throw XCTSkip("Today is the review day, which brings a passed scale back by itself.")
        }
        XCTAssertTrue(done.exists)
        let next = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH %@", "To play one now, review A minor pentatonic")
        )
        XCTAssertTrue(next.firstMatch.exists)
        try app.auditAccessibility()

        // Act: review it now
        app.buttons["Review Now"].click()

        // Assert: the scale played longest ago, for a minute
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].exists)
        XCTAssertTrue(app.buttons["Mark Reviewed"].exists)
    }

    @MainActor
    func testChordChangesAreEnteredChosenAndDrilled() throws {
        // Arrange: a 15-minute session on Song A, at its chord changes step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("15 min", drills: ["Chord changes"])
        // Tune, hear it first and the cold run, then the changes, before
        // the song
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Add Chords…"].waitForExistence(timeout: 5))

        // Act: enter the chords
        app.buttons["Add Chords…"].click()
        app.popovers.textFields.firstMatch.click()
        app.typeText("G D Em C\r")

        // Assert
        XCTAssertTrue(app.staticTexts["Chords: G D Em C"].waitForExistence(timeout: 5))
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
            app.staticTexts["Time's up. How many clean changes?"].waitForExistence(timeout: 10))
        app.buttons["More Clean Changes"].click()
        app.buttons["Save"].click()

        // Assert
        let saved = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Saved 1.'"))
        XCTAssertTrue(saved.firstMatch.waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testFoundChordsAreSuggestedWithTheKeyToConfirmOrChange() throws {
        // Arrange: a song whose chords were found, G D C F three times
        // ending on G, in a session
        let app = FixtureLibrary(songs: ["Song Chorded"]).launch()
        app.startSession("15 min", song: "Song Chorded", drills: ["Chord changes"])

        // Act: on to its chord changes step, after the cold run
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }

        // Assert: the key guessed, the loop found, and F, outside G major,
        // to check by ear
        XCTAssertTrue(app.staticTexts["Key: G major (probably)"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Found in the song: G D C F"].exists)
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(
                    format: "label BEGINSWITH 'Check F by ear' OR value BEGINSWITH 'Check F by ear'"
                )
            ).firstMatch.exists)
        try app.auditAccessibility()

        // Act: take them as the song's chords
        app.buttons["Use These Chords"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Chords: G D C F"].waitForExistence(timeout: 5))

        // Act: change the key
        app.buttons["Change Key…"].click()

        // Assert: the chooser, which passes the audit
        let chooser = app.sheets.firstMatch
        XCTAssertTrue(chooser.waitForExistence(timeout: 5))
        try app.auditAccessibility()

        // Act: it's G Mixolydian, the F being its own
        chooser.radioButtons["G"].click()
        chooser.radioGroups["Mode"].radioButtons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Mixolydian")).firstMatch.click()
        chooser.buttons["Use This Key"].click()

        // Assert: chosen, so no longer a guess
        XCTAssertTrue(app.staticTexts["Key: G Mixolydian"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Confirm Key"].exists)
    }

    @MainActor
    func testTheChordsFollowTheSongsKeyShift() throws {
        // Arrange: G D C F found in a G major song saved up 2 frets, in a
        // session
        let app = FixtureLibrary(songs: ["Song Shifted Chorded"]).launch()
        app.startSession("15 min", song: "Song Shifted Chorded", drills: ["Chord changes"])

        // Act: on to its chord changes step, after the cold run
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }

        // Assert: found and keyed as heard, two frets up
        XCTAssertTrue(
            app.staticTexts["Key: A major (probably), with the song moved up 2 frets"]
                .waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Found in the song: A E D G"].exists)

        // Act: take them as the song's chords
        app.buttons["Use These Chords"].click()

        // Assert: the drill's chords are the ones heard
        XCTAssertTrue(app.staticTexts["Chords: A E D G"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheKeyChooserStillWorksWhileTheSessionIsPaused() throws {
        // Arrange: the key chooser open on the song's chord changes
        let app = FixtureLibrary(songs: ["Song Chorded"]).launch()
        app.startSession("15 min", song: "Song Chorded", drills: ["Chord changes"])
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.staticTexts["Key: G major (probably)"].waitForExistence(timeout: 5))
        app.buttons["Change Key…"].click()
        let chooser = app.sheets.firstMatch
        XCTAssertTrue(chooser.waitForExistence(timeout: 5))

        // Act: the session pauses, as it does when the Mac sleeps; then E,
        // across the rows from G
        app.typeKey("p", modifierFlags: [.option, .command])
        XCTAssertTrue(app.buttons["Resume Session"].waitForExistence(timeout: 5))
        chooser.radioButtons["E"].click()
        chooser.buttons["Use This Key"].click()

        // Assert: chosen, and the session still paused
        XCTAssertTrue(app.staticTexts["Key: E major"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Resume Session"].exists)
    }
}
