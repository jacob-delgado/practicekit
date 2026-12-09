import XCTest

/// Which drill: a scale in the key, type and position chosen, or two chords
/// chosen to change between, with no song needed.
final class DrillChoiceUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Picks `item` from the segments or radio buttons named `label` in the
    /// open sheet.
    @MainActor
    private func pick(_ item: String, in label: String, _ app: XCUIApplication) {
        app.sheets.radioGroups.matching(identifier: label).firstMatch.radioButtons[item].click()
    }

    @MainActor
    func testAChosenScaleAndPositionIsTheScalePracticedAndJournaled() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act: F major, position 3 (frets 5 to 10), for five minutes
        app.buttons["Choose Scale…"].click()
        XCTAssertTrue(
            app.sheets.radioGroups.matching(identifier: "Key").firstMatch.waitForExistence(
                timeout: 5))
        pick("F", in: "Key", app)
        app.sheets.radioButtons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Major (Ionian)")
        )
        .firstMatch.click()
        pick("5–10", in: "Position", app)
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "value BEGINSWITH %@", "F major, position 3: frets 5 to 10")
            ).firstMatch.exists)
        try app.auditAccessibility()
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: the step is that scale
        XCTAssertTrue(app.staticTexts["F major"].waitForExistence(timeout: 10))
        let place = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Position 3.' OR label BEGINSWITH 'Position 3.'"))
        XCTAssertTrue(place.firstMatch.exists)

        // Act: finish, and open the journal
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].waitForExistence(timeout: 10))
        app.buttons["Expand All"].click()

        // Assert: the journal says which scale
        let line = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@ OR label BEGINSWITH %@",
                "Scale, F major, position 3", "Scale, F major, position 3"))
        XCTAssertTrue(line.firstMatch.waitForExistence(timeout: 5))
    }

    /// Chooses `type` on `home` on Today and starts a five-minute session of it.
    @MainActor
    private func startSession(on home: String, _ type: String, in app: XCUIApplication) {
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.buttons["Choose Scale…"].click()
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.waitForExistence(timeout: 5))
        homes.radioButtons[home].firstMatch.click()
        app.sheets.radioButtons.matching(NSPredicate(format: "label BEGINSWITH %@", type))
            .firstMatch
            .click()
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
    }

    @MainActor
    func testAModesChordsTakeTheClickAndTheBarsClickLeavesTheDrone() throws {
        // Arrange: G Mixolydian's step, its click started at the step's tempo
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        startSession(on: "G", "Mixolydian", in: app)
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Stop the Click"].waitForExistence(timeout: 10))
        let chords = app.descendants(matching: .any)["Backing Chords: G – F/G"]
        let drone = app.descendants(matching: .any)["Drone on G"]

        // Act: the chords, the drone under them, then the bar's click
        chords.click()
        let clickTaken = bar.buttons["Start the Click"].waitForExistence(timeout: 5)
        drone.click()
        app.typeKey("k", modifierFlags: .command)

        // Assert: the chords clicked alone; the bar's click stopped them and
        // left the drone
        XCTAssertTrue(clickTaken)
        XCTAssertTrue(bar.buttons["Stop the Click"].waitForExistence(timeout: 5))
        XCTAssertEqual(chords.value as? Int, 0)
        XCTAssertEqual(drone.value as? Int, 1)
    }

    @MainActor
    func testTheEarCheckIsGradedAndGivesTheClickBack() throws {
        // Arrange: G Mixolydian's step, its click started
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        startSession(on: "G", "Mixolydian", in: app)
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Stop the Click"].waitForExistence(timeout: 10))
        let ear = app.groups["Ear check"]

        // Act: start it, then answer each of the five rounds right
        ear.buttons["Start the Ear Check"].click()
        let asking = ear.staticTexts["Round 1 of 5: which did you hear? 0 right so far."]
            .waitForExistence(timeout: 5)
        let clickTaken = bar.buttons["Start the Click"].exists
        try app.auditAccessibility()
        for _ in 0..<5 { ear.buttons["ear-right-choice"].click() }

        // Assert: it took the click while it played, passed, and gave it back
        XCTAssertTrue(asking)
        XCTAssertTrue(clickTaken)
        XCTAssertTrue(ear.staticTexts["Ear: 5 of 5 right. Passed."].waitForExistence(timeout: 5))
        XCTAssertTrue(bar.buttons["Stop the Click"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAModeIsChosenByTheNoteItChanges() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.buttons["Choose Scale…"].click()
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.waitForExistence(timeout: 5))

        // Act: G, then Mixolydian
        homes.element(boundBy: 1).radioButtons["G"].click()
        let mixolydian = app.sheets.radioButtons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Mixolydian")
        ).firstMatch
        mixolydian.click()

        // Assert: the row names the note it changes; the preview, its parent
        XCTAssertTrue(mixolydian.label.contains("G major with F, not F♯"), mixolydian.label)
        let bridge = app.sheets.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@",
                "G Mixolydian is G major with F♯ lowered to F: the notes of C major, with G as home."
            ))
        XCTAssertTrue(bridge.firstMatch.exists)
        try app.auditAccessibility()

        // Act: choose it for five minutes
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: the step is that mode, the note that makes it marked
        XCTAssertTrue(app.staticTexts["G Mixolydian"].waitForExistence(timeout: 10))
        let marked = app.staticTexts.matching(
            NSPredicate(
                format: "value ENDSWITH %@ OR label ENDSWITH %@",
                "The diamond marks F, the note that makes it Mixolydian.",
                "The diamond marks F, the note that makes it Mixolydian."))
        XCTAssertTrue(marked.firstMatch.exists)
        // How to play it, and how to practice it
        assertHowToPlaysGMixolydian(app.groups["How to play it"])
        // Hear what makes it: after G major, and over its backing chords
        let hear = app.groups["Hear what makes it Mixolydian"]
        XCTAssertTrue(hear.buttons["Hear G Major, Then G Mixolydian"].exists)
        XCTAssertTrue(hear.descendants(matching: .any)["Backing Chords: G – F/G"].exists)
        try app.auditAccessibility()
    }

    /// G major's shape with F, the hand moving up a fret at the G string
    /// and again at the B; picked and fretted as any scale; then to the
    /// click, evenly, listening for F.
    @MainActor
    private func assertHowToPlaysGMixolydian(_ howTo: XCUIElement) {
        XCTAssertTrue(
            howTo.staticTexts["Play G major's position 1 with F in place of each F♯."].exists)
        XCTAssertTrue(
            howTo.staticTexts[
                "Move your hand up 1 fret for the G string, then up 1 fret for the B string."
            ]
            .exists)
        XCTAssertTrue(howTo.staticTexts["Alternate your pick: down, up, down, up."].exists)
        // Longer than a query's 128-character identifier: matched by value.
        let fretting =
            "Thumb behind the neck. One finger per fret where the shape allows, fingertips just behind the fret, pressing only hard enough to ring, fingers hovering close."
        XCTAssertTrue(
            howTo.staticTexts.matching(
                NSPredicate(format: "value == %@ OR label == %@", fretting, fretting)
            ).firstMatch.exists)
        // Longer than a query's 128-character identifier: matched by value.
        let pace =
            "One note a click at 80 BPM, then two a click at 60 (120 notes a minute, so faster). 5 clean in a row at 60 BPM or faster passes the shape, and 80 is where to aim: start at 60 if you need to, as right comes before fast. A slower clean run keeps the count where it is; a miss starts it again."
        XCTAssertTrue(
            howTo.staticTexts.matching(
                NSPredicate(format: "value == %@ OR label == %@", pace, pace)
            ).firstMatch.exists)
        XCTAssertTrue(
            howTo.staticTexts[
                "Keep every note even: the same length and loudness, in time with the click."
            ].exists)
        XCTAssertTrue(
            howTo.staticTexts[
                "Over the drone, listen for F: it is the note that makes G Mixolydian sound like itself."
            ].exists)
    }

    @MainActor
    func testTwoChordsWithoutASongDrillTheirChange() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act: chord changes with no song asks for two chords; A to D
        app.chooseDrill("Chord changes")
        XCTAssertTrue(
            app.sheets.radioGroups.matching(identifier: "From").firstMatch.waitForExistence(
                timeout: 5))
        pick("A", in: "From", app)
        pick("D", in: "To", app)
        try app.auditAccessibility()
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: the step is that change
        XCTAssertTrue(app.staticTexts["A to D"].waitForExistence(timeout: 10))

        // Act: a minute on it (two seconds under test), one clean change
        app.radioButtons["2. Practice Changes"].click()
        // Paused, the minute can't start
        app.typeKey("p", modifierFlags: [.command, .option])
        XCTAssertFalse(app.buttons["Start the Minute"].isEnabled)
        app.typeKey("p", modifierFlags: [.command, .option])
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
    func testTheChooserOffersBSevenAndTheFirstMinorBarreChords() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act: open the chooser
        app.chooseDrill("Chord changes")
        let from = app.sheets.radioGroups.matching(identifier: "From").firstMatch
        XCTAssertTrue(from.waitForExistence(timeout: 5))

        // Assert: offered
        for chord in ["B7", "Bm", "F♯m"] {
            XCTAssertTrue(from.radioButtons[chord].exists, chord)
        }

        // Act: Bm to F♯m, for five minutes
        pick("Bm", in: "From", app)
        pick("F♯m", in: "To", app)
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: each in the shape beginners learn, the barre offered too
        XCTAssertTrue(app.staticTexts["Bm to F♯m"].waitForExistence(timeout: 10))
        for (chord, charts) in [("Bm", ["xx4432", "x24432"]), ("F♯m", ["xx4222", "244222"])] {
            for chart in charts {
                XCTAssertTrue(way(chart, toPlay: chord, in: app).exists, "\(chord) \(chart)")
            }
        }
        try app.auditAccessibility()
    }

    /// The way to play `chord` whose frets read `chart`, scrolled into the
    /// window: the grid builds only the ways it shows, and a window with
    /// scroll bars showing fits them one to a row.
    private func way(
        _ chart: String, toPlay chord: String, in app: XCUIApplication
    )
        -> XCUIElement
    {
        let ways = "Ways to play \(chord)"
        let way = app.descendants(matching: .any)[ways].buttons
            .matching(NSPredicate(format: "label CONTAINS %@", chart)).firstMatch
        let page = app.scrollViews.containing(NSPredicate(format: "label == %@", ways)).firstMatch
        for _ in 0..<10 where !way.exists {
            page.scroll(byDeltaX: 0, deltaY: -400)
        }
        return way
    }
}
