import XCTest

/// Theory and Cards: the page, its keys, its lessons, and Space.
final class LearnUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testChoosingAKeyShowsItsChords() throws {
        // Arrange
        let app = openLearn()

        // Act
        app.buttons["D major"].click()

        // Assert: D major's chords, with C♯dim as its seventh, and its
        // I, IV, V, I named by them
        XCTAssertTrue(app.buttons["7: C sharp diminished"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["4: G major"].exists)
        XCTAssertTrue(app.buttons["Hear D major, G major, A major, D major"].exists)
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

        // Act: a link-style button, a link on some systems
        app.descendants(matching: .any)["Also written G flat major"].firstMatch.click()

        // Assert: G♭ major, its IV written C♭, not B
        XCTAssertTrue(app.buttons["4: C flat major"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(
            app.staticTexts["Your songs that use C major’s notes"].waitForExistence(timeout: 5))
        app.links["Song Long (A minor)"].click()
        XCTAssertTrue(app.links["Learn This Key"].waitForExistence(timeout: 30))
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
    func testTheIntervalsLessonHasItsSoundOnTheKeysPage() throws {
        // Arrange: lesson 1 chosen, which has no sound
        let app = openLearn()
        let lesson = app.buttons["2. Intervals by sound and fret"]
        XCTAssertTrue(lesson.waitForExistence(timeout: 5))

        // Act
        lesson.click()

        // Assert: lesson 2's button, which plucks its intervals
        XCTAssertTrue(app.buttons["Hear a Fifth, Then a Major Third"].waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testTheViewChosenComesBackAfterARelaunch() throws {
        // Arrange: Modes chosen on the page's switch
        let app = openLearn()
        let gMajorsModes = app.buttons["A Dorian, which shares its notes with G major"]
        app.radioButtons["Modes"].click()
        XCTAssertTrue(gMajorsModes.waitForExistence(timeout: 5))

        // Act: quit, open again, and go back to the page
        app.relaunch()
        let page = app.outlines["Songs"].staticTexts["Theory and Cards"]
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        page.click()

        // Assert: Modes, though the next lesson is in the Keys chapter
        XCTAssertTrue(gMajorsModes.waitForExistence(timeout: 5))
        XCTAssertEqual(app.radioButtons["Modes"].value as? Int, 1)
    }

    @MainActor
    func testShowItsModesComesBackAfterARelaunch() throws {
        // Arrange: Modes shown from the key's button, not the switch
        let app = openLearn()
        let showItsModes = app.buttons["Show Its Modes"]
        XCTAssertTrue(showItsModes.waitForExistence(timeout: 5))
        showItsModes.click()
        let gMajorsModes = app.buttons["A Dorian, which shares its notes with G major"]
        XCTAssertTrue(gMajorsModes.waitForExistence(timeout: 5))

        // Act: quit, open again, and go back to the page
        app.relaunch()
        let page = app.outlines["Songs"].staticTexts["Theory and Cards"]
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        page.click()

        // Assert: Modes, as the person left it
        XCTAssertTrue(gMajorsModes.waitForExistence(timeout: 5))
        XCTAssertEqual(app.radioButtons["Modes"].value as? Int, 1)
    }

    @MainActor
    func testSpacePlaysAndStopsAModesBackingChords() throws {
        // Arrange: G major's modes, the sidebar still holding the keys
        let app = openLearn()
        app.radioButtons["Modes"].click()
        let chords = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "Backing chords:")
        ).firstMatch
        XCTAssertTrue(chords.waitForExistence(timeout: 5))
        XCTAssertEqual(chords.value as? Int, 0)

        // Act: Space
        app.typeKey(" ", modifierFlags: [])

        // Assert: the chords play, their checkbox on
        expectation(for: NSPredicate(format: "value == 1"), evaluatedWith: chords)
        waitForExpectations(timeout: 5)

        // Act: a darker mode on the row, which takes the keys and plays
        // on; then Space
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "G Mixolydian,"))
            .firstMatch.click()
        app.typeKey(" ", modifierFlags: [])

        // Assert: they stop
        expectation(for: NSPredicate(format: "value == 0"), evaluatedWith: chords)
        waitForExpectations(timeout: 5)
    }
}
