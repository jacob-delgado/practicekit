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
        let saved = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Saved: 1 clean change.'"))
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
        let checkByEar =
            "F isn't in G major. Songs often use chords outside their key, but finding chords can go wrong"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(
                    format: "label BEGINSWITH %@ OR value BEGINSWITH %@", checkByEar, checkByEar)
            ).firstMatch.exists)
        XCTAssertTrue(app.buttons["Hear C to F"].exists)
        try app.auditAccessibility()

        // Act: take them as the song's chords
        app.buttons["Use These Chords"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Chords: G D C F"].waitForExistence(timeout: 5))

        // Act: change the key to G major
        app.buttons["Change Key…"].click()

        // Assert: the chooser, which passes the audit
        let chooser = app.sheets.firstMatch
        XCTAssertTrue(chooser.waitForExistence(timeout: 5))
        try app.auditAccessibility()

        // Act
        chooseKey(in: app, mode: "Major")

        // Assert: chosen, so no longer a guess, and the F the song keeps
        // named under its chords with what to play while it sounds
        XCTAssertTrue(app.staticTexts["Key: G major"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Confirm Key"].exists)
        XCTAssertTrue(
            text(
                in: app, written: "F isn't in G major. Songs do this often: play it as written.",
                spoken: "F major isn't in G major. Songs do this often: play it as written."
            ).exists)
        XCTAssertTrue(borrowedF(in: app).exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testWhyABorrowedChordFitsOpensUnderItAndClosesAgain() throws {
        // Arrange: G D C F in G major, F borrowed
        let app = chordsInGMajor()
        let reason = text(
            in: app,
            beginning: "♭VII is built on F, a fret below F♯, the 7th note of the G major scale.",
            spoken: "flat 7 is built on F, a fret below F sharp,")

        // Act: ask why F fits
        app.buttons["Why F major fits"].click()

        // Assert: what its numeral counts and where it comes from
        XCTAssertTrue(reason.waitForExistence(timeout: 5))
        try app.auditAccessibility()

        // Act: hide it
        app.buttons["Why F major fits"].click()

        // Assert: hidden again
        XCTAssertFalse(reason.exists)

        // Act: open it again, then make it G Mixolydian, the F being its own
        app.buttons["Why F major fits"].click()
        app.buttons["Change Key…"].click()
        chooseKey(in: app, mode: "Mixolydian")

        // Assert
        XCTAssertTrue(app.staticTexts["Key: G Mixolydian"].waitForExistence(timeout: 5))
        XCTAssertFalse(borrowedF(in: app).exists)

        // Act: back to G major
        app.buttons["Change Key…"].click()
        chooseKey(in: app, mode: "Major")

        // Assert: F borrowed again, its reason shut until asked for
        XCTAssertTrue(borrowedF(in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(reason.exists, "opened by itself")
    }

    /// Song Chorded's chord changes step, its found chords G D C F taken as
    /// its chords and its key chosen as G major.
    @MainActor
    private func chordsInGMajor() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song Chorded"]).launch()
        app.startSession("15 min", song: "Song Chorded", drills: ["Chord changes"])
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Use These Chords"].waitForExistence(timeout: 5))
        app.buttons["Use These Chords"].click()
        XCTAssertTrue(app.staticTexts["Chords: G D C F"].waitForExistence(timeout: 5))
        app.buttons["Change Key…"].click()
        chooseKey(in: app, mode: "Major")
        XCTAssertTrue(app.staticTexts["Key: G major"].waitForExistence(timeout: 5))
        return app
    }

    /// The line naming F as borrowed in G major, with what to play while
    /// it sounds.
    @MainActor
    private func borrowedF(in app: XCUIApplication) -> XCUIElement {
        text(
            in: app,
            written:
                "F (♭VII) is borrowed. While F plays, play the note F in place of F♯, a fret lower.",
            spoken:
                "F major (flat 7) is borrowed. While F major plays, play the note F in place of F sharp, a fret lower."
        )
    }

    /// A text that begins with `written`, or with `spoken` as VoiceOver
    /// says it, in its label or its value: which macOS fills differs from
    /// one release to the next (CI's put the spoken words in the value).
    @MainActor
    private func text(
        in app: XCUIApplication, beginning written: String, spoken: String
    )
        -> XCUIElement
    {
        app.staticTexts.matching(
            NSPredicate(
                format:
                    "label BEGINSWITH %@ OR value BEGINSWITH %@ OR label BEGINSWITH %@ OR value BEGINSWITH %@",
                written, written, spoken, spoken)
        ).firstMatch
    }

    /// A text showing `written`, or saying `spoken` to VoiceOver, which
    /// macOS reports as its label or its value.
    @MainActor
    private func text(in app: XCUIApplication, written: String, spoken: String) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(
                format: "label IN %@ OR value IN %@", [written, spoken], [written, spoken])
        ).firstMatch
    }

    /// Chooses G and `mode` in the open key chooser, and uses them.
    @MainActor
    private func chooseKey(in app: XCUIApplication, mode: String) {
        let chooser = app.sheets.firstMatch
        XCTAssertTrue(chooser.waitForExistence(timeout: 5))
        chooser.radioButtons["G"].click()
        chooser.radioGroups["Mode"].radioButtons
            .matching(NSPredicate(format: "label BEGINSWITH %@", mode)).firstMatch.click()
        chooser.buttons["Use This Key"].click()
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
