import XCTest

final class LearnUITests: XCTestCase {
    /// A Dorian's note on the Modes circle, from G major's family.
    private static let aDorian = "A Dorian, which shares its notes with G major"

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openLearn() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        XCTAssertTrue(app.staticTexts["Theory and Cards"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    func testChoosingAKeyShowsItsChords() throws {
        // Arrange
        let app = openLearn()

        // Act
        app.buttons["D major"].click()

        // Assert: D major's chords, with C♯dim as its seventh, and its
        // I, IV, V, I named by them
        XCTAssertTrue(app.buttons["vii°: C sharp dim"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["IV: G"].exists)
        XCTAssertTrue(app.buttons["Play D, G, A, D"].exists)
    }

    @MainActor
    func testFSharpIsAlsoGFlatAndItsFifthIsCSharp() throws {
        // Arrange
        let app = openLearn()
        let fSharp = app.buttons["F sharp major, also written G flat major"]
        XCTAssertTrue(fSharp.waitForExistence(timeout: 5))

        // Act
        fSharp.click()

        // Assert: a fifth above F♯ is C♯, which the circle writes as D♭
        let fifth = "C♯ major (the same notes as D♭ major), a fifth above"
        let neighbors = app.staticTexts.matching(
            NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", fifth, fifth))
        XCTAssertTrue(neighbors.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheKeysOtherSpellingIsChosenBesideItsName() throws {
        // Arrange: F♯ major, which the circle writes large
        let app = openLearn()
        let fSharp = app.buttons["F sharp major, also written G flat major"]
        XCTAssertTrue(fSharp.waitForExistence(timeout: 5))
        fSharp.click()

        // Act
        app.buttons["Also written G flat major"].click()

        // Assert: G♭ major, its IV written C♭, not B
        XCTAssertTrue(app.buttons["IV: C flat"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["G flat major, also written F sharp major"].exists)
    }

    @MainActor
    func testTheLearnPagePassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openLearn()

        // Act & Assert
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "learn"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()
    }

    @MainActor
    func testASongsKeyOpensInTheoryAndCards() throws {
        // Arrange: the long song, guessed to be in A minor
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        // A link, as it goes somewhere.
        let learn = app.links["Learn This Key"]
        XCTAssertTrue(learn.waitForExistence(timeout: 30))

        // Act
        learn.click()

        // Assert: its relative major, C, chosen on the circle
        XCTAssertTrue(app.staticTexts["Theory and Cards"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["C major on the neck"].waitForExistence(timeout: 5))
        // And the song is listed with its own key, a link back to it
        XCTAssertTrue(app.staticTexts["Your songs with these notes"].waitForExistence(timeout: 5))
        app.links["Song Long (A minor)"].click()
        XCTAssertTrue(app.links["Learn This Key"].waitForExistence(timeout: 30))
    }

    @MainActor
    private func ladderRung(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
    }

    @MainActor
    func testKeysComeFirstAndModesShowTheKeysFamily() throws {
        // Arrange
        let app = openLearn()
        XCTAssertEqual(app.radioButtons["Keys"].value as? Int, 1)

        // Act: modes of G major, then one step darker on the ladder
        app.radioButtons["Modes"].click()
        let family = app.buttons[Self.aDorian].waitForExistence(timeout: 5)
        ladderRung("G Mixolydian", in: app).click()

        // Assert: Mixolydian on G, the note that fell and the chord that tells
        XCTAssertTrue(family)
        XCTAssertTrue(app.staticTexts["G Mixolydian on the neck"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["One step darker than G Ionian: F♯ becomes F."].exists)
        XCTAssertTrue(
            app.staticTexts[
                "The diamond marks the F chord: the backing plays it against home because it holds F, the note that makes the mode."
            ].exists)
        XCTAssertTrue(
            app.buttons["Backing chords: G – F/G"].exists
                || app.checkBoxes["Backing chords: G – F/G"].exists)
        XCTAssertTrue(app.buttons["Hear the Scale over a Drone"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testAroundTheArcHomeMovesAndTheNotesStay() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Modes"].click()
        let dorian = app.buttons[Self.aDorian]
        XCTAssertTrue(dorian.waitForExistence(timeout: 5))

        // Act
        dorian.click()

        // Assert: A is home, the notes still G major's
        XCTAssertTrue(app.staticTexts["A Dorian on the neck"].waitForExistence(timeout: 5))
        let said = "A Dorian shares its notes with G major"
        let center = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR value == %@", said, said))
        XCTAssertTrue(center.firstMatch.exists)
    }

    @MainActor
    func testBackToKeysShowsTheModesParentKey() throws {
        // Arrange: E Phrygian, which shares its notes with C major
        let app = openLearn()
        app.buttons["C major"].click()
        app.radioButtons["Modes"].click()
        let phrygian = app.buttons["E Phrygian, which shares its notes with C major"]
        XCTAssertTrue(phrygian.waitForExistence(timeout: 5))
        phrygian.click()

        // Act
        app.radioButtons["Keys"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["C major on the neck"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAModeIsPracticedInToday() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Modes"].click()
        let mixolydian = ladderRung("G Mixolydian", in: app)
        XCTAssertTrue(mixolydian.waitForExistence(timeout: 5))
        mixolydian.click()

        // Act
        app.buttons["Practice G Mixolydian in Today"].click()

        // Assert: Today, with that scale chosen: a session of it is that mode
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.staticTexts["G Mixolydian"].waitForExistence(timeout: 10))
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
        XCTAssertTrue(mixolydian.waitForExistence(timeout: 5))
        mixolydian.click()
        return app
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
        XCTAssertTrue(homeChord.waitForExistence(timeout: 5))

        // Act: two bars of G, then two of F over G, over and over
        app.descendants(matching: .any)["Backing chords: G – F/G"].firstMatch.click()

        // Assert
        let overF = text(
            beginning: "Now F/G: bright, its notes to land on; the diamond, F", in: app)
        XCTAssertTrue(overF.waitForExistence(timeout: 25))
        try app.auditAccessibility()
    }

    @MainActor
    func testAModeGrowsFromAPentatonicBox() {
        // Arrange
        let app = openMixolydian()

        // Act
        app.radioButtons["From Pentatonic"].click()

        // Assert: the key names the diamond as the sentence does
        XCTAssertTrue(
            app.staticTexts[
                "G major pentatonic, a box you know. It adds C, a square, and F, the diamond: the ♭7 that makes it Mixolydian."
            ].waitForExistence(timeout: 5))
        let key = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Marks:'"))
            .firstMatch
        let marks = key.value as? String ?? ""
        XCTAssertTrue(marks.contains("The note that makes the mode"), marks)
        XCTAssertTrue(marks.contains("Added to G major pentatonic"), marks)
    }

    @MainActor
    func testKeysOfferOnlyTheirOwnNeckViews() {
        // Arrange
        let app = openMixolydian()
        app.radioButtons["Targets"].click()

        // Act
        app.radioButtons["Keys"].click()

        // Assert: back to the notes, C major's
        XCTAssertTrue(app.staticTexts["Orange: C, home."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.radioButtons["Targets"].exists)
    }

    @MainActor
    func testAModesOwnCardsAskAboutItOnAnotherHome() {
        // Arrange: G Mixolydian on the page
        let app = openMixolydian()

        // Act
        app.radioButtons["A Fifth Up"].click()

        // Assert: D Mixolydian, a fifth up, so the answer isn't on the page
        XCTAssertTrue(
            app.staticTexts["Which note makes D Mixolydian different from D major?"]
                .waitForExistence(timeout: 5))
    }

    @MainActor
    func testAModesLessonPlaysTheModeOverItsChords() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Modes"].click()
        let lesson = app.buttons["2. Mixolydian: major with a flat 7th"]
        XCTAssertTrue(lesson.waitForExistence(timeout: 5))
        lesson.click()
        XCTAssertTrue(
            text(beginning: "G Mixolydian is G major with F♯ lowered to F:", in: app)
                .waitForExistence(timeout: 5))

        // Act
        app.buttons["Hear G Mixolydian Over Its Chords"].click()

        // Assert: G Mixolydian shown, its chords playing
        let chords = app.descendants(matching: .any)["Backing chords: G – F/G"].firstMatch
        XCTAssertTrue(chords.waitForExistence(timeout: 5))
        XCTAssertEqual(
            chords.value as? Int, 1, "the chords play: \(String(describing: chords.value))")
        try app.auditAccessibility()
    }

    @MainActor
    func testComingBackKeepsTheViewChosen() throws {
        // Arrange: the page switched to Modes, then Today
        let app = openLearn()
        app.radioButtons["Modes"].click()
        XCTAssertTrue(app.buttons[Self.aDorian].waitForExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()

        // Assert: Modes, as left
        XCTAssertTrue(app.buttons[Self.aDorian].waitForExistence(timeout: 5))
        XCTAssertEqual(app.radioButtons["Modes"].value as? Int, 1)
    }

    @MainActor
    func testAModesLessonShowsModesAndTheViewMenuKeepsTheLesson() throws {
        // Arrange: the page on Keys
        let app = openLearn()
        let lesson = app.buttons["2. Mixolydian: major with a flat 7th"]
        XCTAssertTrue(lesson.waitForExistence(timeout: 5))
        let text = text(beginning: "G Mixolydian is G major with F♯ lowered to F:", in: app)

        // Act: the Modes chapter's lesson
        lesson.click()

        // Assert: the page shows the modes
        XCTAssertTrue(text.waitForExistence(timeout: 5))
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
    func testALessonMarkedDoneMovesNextAlong() throws {
        // Arrange
        let app = openLearn()
        let first = app.buttons["1. Notes and half steps"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertEqual(first.value as? String, "Next")
        first.click()

        // Act
        app.checkBoxes["Lesson done"].click()

        // Assert
        XCTAssertEqual(first.value as? String, "Done")
        XCTAssertEqual(app.buttons["2. Intervals by sound and fret"].value as? String, "Next")
        try app.auditAccessibility()
    }

    @MainActor
    func testTheModesLessonsSayWhatTheyBuildOnAndStayOpen() {
        // Arrange
        let app = openLearn()

        // Act
        app.radioButtons["Modes"].click()
        app.buttons["4. Find a song’s mode by one chord"].click()

        // Assert: advice, not a lock
        let advice =
            "Best after the Keys lessons, A minor pentatonic (position 1), G major pentatonic (position 1), G major (open position), A natural minor (position 1) and C major (position 1). They're open now; this is only advice."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", advice, advice)
            ).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(
            text(
                beginning:
                    "Find home first: the chord the song keeps coming back to, and whether it’s major or minor.",
                in: app
            )
            .waitForExistence(timeout: 5))
    }
}
