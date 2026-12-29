import XCTest

/// Theory and Cards' Modes view: the circle, the row of modes, the neck,
/// and the lessons that show them.
final class ModesUITests: UITestCase {
    /// A Dorian's note on the Modes circle, from G major's family.
    private static let aDorian = "A Dorian, which shares its notes with G major"

    /// Along the way, a chord's help tag says it plays, and A Fifth Up
    /// holds the mode's six cards.
    @MainActor
    func testKeysComeFirstAndModesShowTheKeysFamily() throws {
        // Arrange
        let app = openLearn()
        XCTAssertEqual(app.radioButtons["Keys"].value as? Int, 1)

        // Act: modes of G major, then one step darker on the ladder
        app.radioButtons["Modes"].click()
        let family = app.buttons[Self.aDorian].appears(within: 5)
        ladderRung("G Mixolydian", in: app).click()

        // Assert: Mixolydian on G, the note that fell and the chord that
        // tells, under a circle whose rule is worked on G
        XCTAssertTrue(family)
        XCTAssertTrue(app.staticTexts["G Mixolydian on the neck"].appears(within: 5))
        XCTAssertTrue(
            text(beginning: "On G, darker step by step: G Lydian has 2 sharps", in: app).exists,
            "the circle's rule worked on G")
        XCTAssertTrue(app.staticTexts["One step darker than G Ionian: F♯ becomes F."].exists)
        XCTAssertTrue(
            app.staticTexts[
                "The diamond marks the F chord: the backing plays it against home because it holds F, the note that makes the mode."
            ].exists)
        XCTAssertTrue(
            app.buttons["Backing chords: G major, F major over G"].exists
                || app.checkBoxes["Backing chords: G major, F major over G"].exists)
        XCTAssertTrue(app.buttons["Hear the Scale over a Drone"].exists)
        // and A Fifth Up's deck named for D Mixolydian, which it asks
        // about, so the answer isn't on the page (what it asks is
        // CardDealTests')
        XCTAssertTrue(app.radioButtons["D Mixolydian"].exists)
        try app.auditAccessibility()

        // Act: the pointer over a chord, after the audit, which a help
        // tag left showing would cover, with the app active again: AppKit
        // shows no help tag in an inactive app, and after the audit the
        // pointer found none
        app.activate()
        let chord = chordTile("flat 7: F major", in: app)
        chord.hover()

        // Assert: its help says it plays
        XCTAssertTrue(
            app.showsHelpTag(of: chord, saying: "Hear F", within: 5),
            "the F chord's help tag, Hear F")

        // Act: A Fifth Up's deck
        app.chooseDeck("D Mixolydian")

        // Assert: six cards about D Mixolydian, its notes and the
        // pentatonic it grows from among them
        XCTAssertTrue(
            text(beginning: "Card 1 of 6", in: app).appears(within: 5),
            "D Mixolydian's six cards")
    }

    /// Along the way, a rung's help tag names the row's keys, a rung
    /// says its place in the row, and Return still reaches the flash card
    /// while the row has the keys: its arrows are the row's, its Return
    /// the card's.
    @MainActor
    func testTheRowOfModesStepsBrighterAndDarkerByArrowKey() throws {
        // Arrange: G Mixolydian chosen on the row, which takes the keys
        let app = openMixolydian()
        XCTAssertTrue(
            app.staticTexts["G Mixolydian on the neck"].appears(within: 5))

        // Act: the pointer over a rung
        let dorian = ladderRung("G Dorian", in: app)
        dorian.hover()

        // Assert: its help names the keys
        XCTAssertTrue(
            app.showsHelpTag(
                of: dorian,
                saying:
                    "Show G Dorian; ← and → step brighter or darker, and Space starts the backing chords or stops what’s playing",
                within: 5),
            "the rung's help tag, naming ←, → and Space")

        // Act: one step darker, back, then ↓ and ⌘→, which are the page's
        // and the app's
        app.typeKey(.rightArrow, modifierFlags: [])
        let darker = app.staticTexts["G Dorian on the neck"].appears(within: 5)
        app.typeKey(.leftArrow, modifierFlags: [])
        let back = app.staticTexts["G Mixolydian on the neck"].appears(within: 5)
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert
        XCTAssertTrue(darker, "→ went one step darker")
        XCTAssertTrue(back, "← came back")
        XCTAssertTrue(ladderRung("G Mixolydian", in: app).isSelected, "↓ and ⌘→ left it")
        XCTAssertEqual(
            ladderRung("G Mixolydian", in: app).value as? String, "3 of 7",
            "VoiceOver hears its place in the row")
        XCTAssertFalse(app.staticTexts["G Dorian on the neck"].exists)

        // Act: Return twice, the row still holding the keys
        app.typeKey(.return, modifierFlags: [])
        let dealt = app.buttons["Show Answer"].appears(within: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: the card took both, starting the Fretboard deck, then
        // showing its first card's answer
        XCTAssertTrue(dealt, "Return started the Fretboard cards")
        XCTAssertTrue(app.buttons["I Knew It"].appears(within: 5), "Return showed the answer")
        XCTAssertTrue(ladderRung("G Mixolydian", in: app).isSelected, "the row kept its rung")
    }

    @MainActor
    func testAroundTheArcHomeMovesAndTheNotesStay() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Modes"].click()
        let dorian = app.buttons[Self.aDorian]
        XCTAssertTrue(dorian.appears(within: 5))

        // Act
        dorian.click()

        // Assert: A is home, the notes still G major's
        XCTAssertTrue(app.staticTexts["A Dorian on the neck"].appears(within: 5))
        let said = "A Dorian shares its notes with G major"
        let center = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR value == %@", said, said))
        XCTAssertTrue(center.firstMatch.exists)
    }

    @MainActor
    func testANoteOnTheCircleShowsItsKeysFamily() throws {
        // Arrange: E Phrygian, which shares its notes with C major
        let app = openLearn()
        app.buttons["C major"].click()
        app.radioButtons["Modes"].click()
        let phrygian = app.buttons["E Phrygian, which shares its notes with C major"]
        XCTAssertTrue(phrygian.appears(within: 5))
        phrygian.click()

        // Act: the D beside "Dorian"
        let circle = app.descendants(matching: .any)["Circle of fifths: C major's family of modes"]
        circle.buttons["D"].click()

        // Assert: D major's family from its Ionian, not D Phrygian
        XCTAssertTrue(app.staticTexts["D Ionian on the neck"].appears(within: 5))
    }

    @MainActor
    func testBackToKeysShowsTheModesParentKey() throws {
        // Arrange: E Phrygian, which shares its notes with C major
        let app = openLearn()
        app.buttons["C major"].click()
        app.radioButtons["Modes"].click()
        let phrygian = app.buttons["E Phrygian, which shares its notes with C major"]
        XCTAssertTrue(phrygian.appears(within: 5))
        phrygian.click()

        // Act
        app.radioButtons["Keys"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["C major on the neck"].appears(within: 5))
    }

    @MainActor
    func testAModeIsPracticedInToday() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Modes"].click()
        let mixolydian = ladderRung("G Mixolydian", in: app)
        XCTAssertTrue(mixolydian.appears(within: 5))
        mixolydian.click()

        // Act
        app.buttons["Practice G Mixolydian in Today"].click()

        // Assert: Today, with that scale chosen: a session of it is that mode
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.staticTexts["G Mixolydian"].appears(within: 10))
    }

    @MainActor
    func testTheTargetsKeyNamesTheBrightNotes() {
        // Arrange
        let app = openMixolydian()

        // Act
        app.radioButtons["Targets"].click()

        // Assert: the key says what the bright dots are, and that notes play
        let key = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH 'Marks:' OR value BEGINSWITH 'Marks:'")
        ).firstMatch
        XCTAssertTrue(key.appears(within: 5))
        let marks = [key.label, key.value as? String ?? ""].joined(separator: " ")
        XCTAssertTrue(marks.contains("Bright: the chord's notes, to land on"), marks)
        XCTAssertTrue(marks.contains("Click any note to hear it"), marks)
    }

    @MainActor
    func testTheTargetsFollowTheBackingChords() throws {
        // Arrange
        let app = openMixolydian()
        app.radioButtons["Targets"].click()
        let homeChord = text(
            beginning:
                "Start the backing chords and the targets follow each chord. Now the home chord, G:",
            in: app)
        XCTAssertTrue(homeChord.appears(within: 5))

        // Act: two bars of G, then two of F over G, over and over
        app.descendants(matching: .any)["Backing chords: G major, F major over G"].firstMatch
            .click()

        // Assert
        let overF = text(
            beginning: "Now F/G: bright, its notes to land on; the diamond, F", in: app)
        XCTAssertTrue(overF.appears(within: 25))
        try app.auditAccessibility()
    }

    @MainActor
    func testAModeGrowsFromAPentatonicBox() {
        // Arrange
        let app = openMixolydian()

        // Act
        app.radioButtons["From Pentatonic"].click()

        // Assert: the key names the diamond as the sentence does (a query
        // string over 128 characters is refused, so a predicate)
        let legend =
            "The major pentatonic's position 1 (the minor pentatonic's box 2 shape), moved to G, bright. Index finger at fret 2, one finger per fret. It adds C, marked by squares, and F, the diamond: the ♭7 that makes it Mixolydian. Faded: the rest of the scale."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", legend, legend)
            )
            .firstMatch.appears(within: 5))
        let key = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Marks:' OR value BEGINSWITH 'Marks:'")
        ).firstMatch
        let marks = [key.label, key.value as? String ?? ""].joined(separator: " ")
        XCTAssertTrue(
            marks.contains("F (flat 7): the note that turns G major into G Mixolydian"), marks)
        XCTAssertTrue(
            marks.contains("Not in G major pentatonic: added by G Mixolydian"), marks)
    }

    @MainActor
    func testKeysOfferOnlyTheirOwnNeckViews() {
        // Arrange
        let app = openMixolydian()
        app.radioButtons["Targets"].click()

        // Act
        app.radioButtons["Keys"].click()

        // Assert: back to the notes, C major's
        let board = app.images.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
                "Fretboard: the notes of C major", "Fretboard: the notes of C major")
        ).firstMatch
        XCTAssertTrue(board.appears(within: 5))
        XCTAssertTrue("\(board.label) \(board.value ?? "")".contains("showing notes"))
        XCTAssertFalse(app.radioButtons["Targets"].exists)
    }

    @MainActor
    func testAModesLessonPlaysTheModeOverItsChords() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Modes"].click()
        let lesson = app.buttons["2. Mixolydian: major with a flat 7th"]
        XCTAssertTrue(lesson.appears(within: 5))
        lesson.click()
        XCTAssertTrue(
            text(beginning: "G Mixolydian is G major with F♯ lowered to F:", in: app)
                .appears(within: 5))

        // Act
        app.buttons["Hear G Mixolydian over Its Chords"].click()

        // Assert: G Mixolydian shown, its chords playing
        let chords = app.descendants(matching: .any)["Backing chords: G major, F major over G"]
            .firstMatch
        XCTAssertTrue(chords.appears(within: 5))
        XCTAssertEqual(
            chords.value as? Int, 1, "the chords play: \(String(describing: chords.value))")
        try app.auditAccessibility()
    }

    @MainActor
    func testComingBackKeepsTheViewChosen() throws {
        // Arrange: the page switched to Modes, then Today
        let app = openLearn()
        app.radioButtons["Modes"].click()
        XCTAssertTrue(app.buttons[Self.aDorian].appears(within: 5))
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))

        // Act
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()

        // Assert: Modes, as left
        XCTAssertTrue(app.buttons[Self.aDorian].appears(within: 5))
        XCTAssertEqual(app.radioButtons["Modes"].value as? Int, 1)
    }

    @MainActor
    func testAModesLessonShowsModesAndTheViewMenuKeepsTheLesson() throws {
        // Arrange: the page on Keys
        let app = openLearn()
        let lesson = app.buttons["2. Mixolydian: major with a flat 7th"]
        XCTAssertTrue(lesson.appears(within: 5))
        let text = text(beginning: "G Mixolydian is G major with F♯ lowered to F:", in: app)

        // Act: the Modes chapter's lesson
        lesson.click()

        // Assert: the page shows the modes
        XCTAssertTrue(text.appears(within: 5))
        XCTAssertEqual(app.radioButtons["Modes"].value as? Int, 1)

        // Act: View › Keys
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Keys"].click()

        // Assert: keys shown, the lesson still chosen
        XCTAssertEqual(app.radioButtons["Keys"].value as? Int, 1)
        XCTAssertTrue(text.exists)
        XCTAssertTrue(lesson.isSelected)
    }

    @MainActor
    func testTheModesLessonsSayWhatTheyBuildOnAndStayOpen() {
        // Arrange
        let app = openLearn()

        // Act
        app.radioButtons["Modes"].click()
        app.buttons["6. Find a song’s mode by one chord"].click()

        // Assert: advice, not a lock
        let advice =
            "Best after the Keys lessons, A minor pentatonic (box 1), G major pentatonic (position 1), G major (open position), A natural minor (position 1) and C major (position 1). You can start the modes now; this is only advice."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", advice, advice)
            ).firstMatch.appears(within: 5))
        XCTAssertTrue(
            text(
                beginning:
                    "Find home first: the chord the song keeps coming back to, and whether it’s major or minor.",
                in: app
            )
            .appears(within: 5))
    }
}

/// The suite's steps, apart from its tests.
extension ModesUITests {
    /// The row of modes' rung for `name`, found within the row: the
    /// circle's button for the same mode begins with its name too, "G
    /// Mixolydian, which shares its notes with C major", and comes first.
    @MainActor
    private func ladderRung(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["Brighter to darker"].firstMatch
            .buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
    }

    /// The chord tile whose name begins `spoken`, its row scrolled into
    /// sight first: the row's grid is lazy, so a tile joins the tree only
    /// once it's on screen, and the diamond's chord says more after its
    /// name.
    @MainActor
    private func chordTile(_ spoken: String, in app: XCUIApplication) -> XCUIElement {
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Chords in ")).firstMatch
        ColdRunUITests.scroll(app.scrollViews["Detail"], toShow: row)
        return app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", spoken)).firstMatch
    }

    /// Text that starts with `start`: a query names at most 128 characters.
    @MainActor
    private func text(beginning start: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
        ).firstMatch
    }

    @MainActor
    private func openMixolydian() -> XCUIApplication {
        let app = openLearn()
        app.radioButtons["Modes"].click()
        let mixolydian = ladderRung("G Mixolydian", in: app)
        XCTAssertTrue(mixolydian.appears(within: 5))
        mixolydian.click()
        return app
    }
}
