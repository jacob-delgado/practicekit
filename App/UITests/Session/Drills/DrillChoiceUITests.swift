import XCTest

/// Which scale drill: a scale in the key, type and position chosen, and
/// heard before it is chosen.
final class DrillChoiceUITests: UITestCase {
    @MainActor
    func testAChosenScaleAndPositionIsTheScalePracticedAndJournaled() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))

        // Act: F major, position 3 (frets 5 to 8), for five minutes
        app.buttons["Choose Scale…"].click()
        XCTAssertTrue(
            app.sheets.radioGroups.matching(identifier: "Key").firstMatch.appears(within: 5))
        app.pick("F", in: "Key")
        app.sheets.radioButtons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Major (Ionian)")
        )
        .firstMatch.click()
        app.pick("Frets 5 to 8, position 3", in: "Position")
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "value BEGINSWITH %@", "F major: position 3, frets 5 to 8")
            ).firstMatch.exists)
        try app.auditAccessibility()

        // Act: hear it before choosing
        app.sheets.buttons["Hear F Major"].click()

        // Assert: it plays, until stopped
        XCTAssertTrue(app.sheets.buttons["Stop the Scale"].appears(within: 5))

        // Act: stop it, choose it, for five minutes
        app.sheets.buttons["Stop the Scale"].click()
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: the step is that scale
        XCTAssertTrue(app.staticTexts["F major"].appears(within: 10))
        let place = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@ OR label BEGINSWITH %@",
                "Position 3, frets 5 to 8.", "Position 3, frets 5 to 8."))
        XCTAssertTrue(place.firstMatch.exists)

        // Act: finish, and open the journal
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].appears(within: 10))
        app.buttons["Expand All"].click()

        // Assert: the journal says which scale
        let line = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@ OR label BEGINSWITH %@",
                "Scale, F major, position 3", "Scale, F major, position 3"))
        XCTAssertTrue(line.firstMatch.appears(within: 5))
    }

    /// Chooses `type` on `home` on Today and starts a five-minute session of it.
    @MainActor
    private func startSession(on home: String, _ type: String, in app: XCUIApplication) {
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.buttons["Choose Scale…"].click()
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.appears(within: 5))
        homes.radioButtons[home].firstMatch.click()
        app.chooseType(type)
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
    }

    @MainActor
    func testChoosingWhileTheScalePlaysGivesTheClickBack() throws {
        // Arrange: the click running on Today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Start the Click"].appears(within: 10))
        bar.buttons["Start the Click"].click()
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))

        // Act: hear a scale in the chooser, which takes the click
        app.buttons["Choose Scale…"].click()
        app.sheets.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Hear ' OR title BEGINSWITH 'Hear '")
        ).firstMatch.click()
        let taken = bar.buttons["Start the Click"].appears(within: 5)
        app.sheets.buttons["Choose"].click()

        // Assert: the click is back once the chooser closes
        XCTAssertTrue(taken)
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))
    }

    @MainActor
    func testAModesChordsTakeTheClickAndTheBarsClickLeavesTheDrone() throws {
        // Arrange: G Mixolydian's step, its click started at the step's tempo
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        startSession(on: "G", "Mixolydian", in: app)
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 10))
        let chords = app.descendants(matching: .any)["Backing chords: G major, F major over G"]
        let drone = app.descendants(matching: .any)["A steady G (a drone)"]

        // Act: the chords, the drone under them, then the bar's click
        chords.click()
        let clickTaken = bar.buttons["Start the Click"].appears(within: 5)
        drone.click()
        app.typeKey("k", modifierFlags: .command)

        // Assert: the chords clicked alone; the bar's click stopped them and
        // left the drone
        XCTAssertTrue(clickTaken)
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))
        XCTAssertEqual(chords.value as? Int, 0)
        XCTAssertEqual(drone.value as? Int, 1)
    }

    @MainActor
    func testTheStepsClickLentToTheChordsEndsWithTheSession() throws {
        // Arrange: G Mixolydian's step, its click started by the step and
        // lent to the backing chords
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        startSession(on: "G", "Mixolydian", in: app)
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 10))
        app.descendants(matching: .any)["Backing chords: G major, F major over G"].click()
        XCTAssertTrue(bar.buttons["Start the Click"].appears(within: 5))

        // Act: stop the session, then close its summary
        app.stopSession()
        app.sheets.buttons["Done"].click()

        // Assert: back on Today, the step's click is not given back: it
        // would start as the step's view goes, or a hop after, and Start
        // the Click showed before the session stopped, so it is watched
        // for a second
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        XCTAssertTrue(bar.buttons["Stop the Click"].staysAway(for: 1))
        XCTAssertTrue(bar.buttons["Start the Click"].exists, "the click is off")
    }

    @MainActor
    func testAStepWithNoTempoLeavesYourClickLentToTheChords() throws {
        // Arrange: ten minutes on Song A, your own click started, then lent
        // to G Mixolydian's chords in Theory and Cards
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("10 min")
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Start the Click"].appears(within: 10))
        bar.buttons["Start the Click"].click()
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.radioButtons["Modes"].click()
        let lesson = app.buttons["2. Mixolydian: major with a flat 7th"]
        XCTAssertTrue(lesson.appears(within: 5))
        lesson.click()
        app.buttons["Hear G Mixolydian over Its Chords"].click()
        XCTAssertTrue(bar.buttons["Start the Click"].appears(within: 5))

        // Act: the next step, with no tempo either, then the chords stopped
        app.menuBars.menuItems["Next Step"].click()
        app.descendants(matching: .any)["Backing chords: G major, F major over G"].firstMatch
            .click()

        // Assert: your click is given back
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))
    }

    @MainActor
    func testTheEarCheckIsGradedAndGivesTheClickBack() throws {
        // Arrange: G Mixolydian's step, its click started
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        startSession(on: "G", "Mixolydian", in: app)
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 10))
        let ear = app.groups["Ear check"]

        // Act: start it, then answer each of the ten rounds right
        ear.buttons["Start the Ear Check"].click()
        let asking = ear.staticTexts["Round 1 of 10: which did you hear? 0 right so far."]
            .appears(within: 5)
        let clickTaken = bar.buttons["Start the Click"].exists
        try app.auditAccessibility()
        for _ in 0..<10 { ear.buttons["ear-right-choice"].click() }

        // Assert: it took the click while it played, passed, said the last
        // round right, and gave the click back
        XCTAssertTrue(asking)
        XCTAssertTrue(clickTaken)
        XCTAssertTrue(ear.staticTexts["Ear: 10 of 10 right. Passed."].appears(within: 5))
        XCTAssertTrue(ear.saying(beginning: "Round 10: right, that was G ").exists)
        XCTAssertTrue(ear.buttons["Check Again"].exists, "passed, not offered as if not started")
        XCTAssertFalse(ear.buttons["Start the Ear Check"].exists)
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))
    }

    /// Along the way, a round is answered by its key, as a hand on the
    /// guitar answers it.
    @MainActor
    func testAnEarCheckStartedOnOneModeEndsWhenAnotherIsChosen() throws {
        // Arrange: G Mixolydian's ear check started
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        startSession(on: "G", "Mixolydian", in: app)
        let ear = app.groups["Ear check"]
        XCTAssertTrue(ear.buttons["Start the Ear Check"].appears(within: 10))
        ear.buttons["Start the Ear Check"].click()
        XCTAssertTrue(ear.buttons["ear-right-choice"].appears(within: 5))

        // Act: round 1 answered by its key, 2 for G Mixolydian
        app.typeKey("2", modifierFlags: [])

        // Assert: on to round 2, round 1 said
        let secondRound = ear.saying(beginning: "Round 2 of 10: which did you hear?")
        XCTAssertTrue(secondRound.appears(within: 5))
        XCTAssertTrue(ear.saying(beginning: "Round 1: ").exists)

        // Act: A Dorian chosen in the step
        app.buttons["Choose Scale…"].click()
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.appears(within: 5))
        homes.radioButtons["A"].firstMatch.click()
        app.chooseType("Dorian")
        app.sheets.buttons["Choose"].click()

        // Assert: A Dorian's own check, not yet started
        XCTAssertTrue(app.staticTexts["A Dorian"].appears(within: 10))
        XCTAssertTrue(ear.buttons["Start the Ear Check"].appears(within: 5))
        XCTAssertFalse(secondRound.exists)
    }

    @MainActor
    func testAModeIsChosenByTheNoteItChanges() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.buttons["Choose Scale…"].click()
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.appears(within: 5))

        // Act: G, then Mixolydian, among the modes
        homes.element(boundBy: 1).radioButtons["G"].click()
        app.pick("Modes", in: "Family")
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
        XCTAssertTrue(app.staticTexts["G Mixolydian"].appears(within: 10))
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
        XCTAssertTrue(
            hear.descendants(matching: .any)["Backing chords: G major, F major over G"].exists)
        try app.auditAccessibility()
    }

    /// G major's position with F, the higher F on the B string, as fret 1
    /// would stretch the hand to the nut; started on G under the second
    /// finger; picked and fretted as any scale; then to the click, evenly,
    /// listening for F.
    @MainActor
    private func assertHowToPlaysGMixolydian(_ howTo: XCUIElement) {
        // Longer than a query's 128-character identifier: matched by value.
        let shape =
            "Play G major's position 1 with F in place of each F♯; the higher F is on the B string, fret 6, not the high E string's fret 1."
        XCTAssertTrue(
            howTo.staticTexts.matching(
                NSPredicate(format: "value == %@ OR label == %@", shape, shape)
            ).firstMatch.exists)
        XCTAssertTrue(
            howTo.staticTexts[
                "Start on G, fret 3 on the low E string, with your second finger; your first finger rests over fret 2."
            ]
            .exists)
        XCTAssertTrue(
            howTo.staticTexts[
                "Move your hand up a fret for the B string: frets 3, 5 and 6 with fingers 1, 3 and 4."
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
            "Aim for one note per click at 80 BPM, then two per click at 60 (120 notes a minute, so faster). Start at 60 if you need to: right comes before fast."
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
}

extension XCUIElement {
    /// What inside says, as its label or value, something beginning
    /// `start`: an ear check's round, whose count right varies.
    @MainActor
    fileprivate func saying(beginning start: String) -> XCUIElement {
        descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
        ).firstMatch
    }
}
