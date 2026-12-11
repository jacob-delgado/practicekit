import XCTest

/// The Learn page's flash card: its decks and its keys.
final class FlashCardUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAFlashCardIsAnsweredFromTheKeyboard() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Fretboard"].click()
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))

        // Act: Return shows the answer, then Return means I knew it
        app.typeKey(.return, modifierFlags: [])
        let answered = app.buttons["I Knew It"].waitForExistence(timeout: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: the answer shown, then on to the next card
        XCTAssertTrue(answered)
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testANewPersonStartsOnTheFretboardOnReturn() throws {
        // Arrange: a new library, where no card has been answered
        let app = openLearn()
        let start = app.buttons["Start Fretboard Cards"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert: the Fretboard deck, its first card from the low E string
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.radioButtons["Fretboard"].isSelected)
    }

    @MainActor
    func testAFretboardCardShowsOnlyItsPlaceAndHidesItsNoteUntilItsAnswer() throws {
        // Arrange
        let app = openLearn()
        let neck = { (text: String) in
            app.images.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", text, text)
            ).firstMatch
        }

        // Act: open the Fretboard deck
        app.radioButtons["Fretboard"].click()

        // Assert: its place alone, its note hidden
        XCTAssertTrue(neck("Fretboard: the place the card asks about").waitForExistence(timeout: 5))

        // Act: show the answer
        app.buttons["Show Answer"].click()

        // Assert: its note named at its place
        XCTAssertTrue(neck("Fretboard: ").waitForExistence(timeout: 5))
        XCTAssertTrue(
            neck("Fretboard: the place the card asks about").waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testTheCardsMenuShowsTheAnswerAndAnswersIt() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Fretboard"].click()
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))
        let cards = app.menuBars.menuBarItems["Cards"]

        // Act: Cards › Show Answer, then Cards › Not Yet
        cards.click()
        app.menuItems["Show Answer"].click()
        let answered = app.buttons["Not Yet"].waitForExistence(timeout: 5)
        cards.click()
        app.menuItems["Not Yet"].click()

        // Assert: the answer shown, then on to the next card
        XCTAssertTrue(answered)
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testChordNoteCardsHaveADeck() throws {
        // Arrange
        let app = openLearn()

        // Act
        app.radioButtons["Chord Notes"].click()

        // Assert: an open chord's notes asked first
        let question = app.staticTexts.matching(
            NSPredicate(
                format:
                    "label BEGINSWITH 'Which notes are in' OR value BEGINSWITH 'Which notes are in'"
            ))
        XCTAssertTrue(question.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testLessonTwosIntervalCardsHaveADeck() throws {
        // Arrange
        let app = openLearn()

        // Act
        app.radioButtons["Intervals"].click()

        // Assert: by ear or by size, whichever comes first today
        let question = app.staticTexts.matching(
            NSPredicate(
                format:
                    "value == 'Which interval do you hear?' OR value BEGINSWITH 'How many semitones'"
            ))
        XCTAssertTrue(question.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testWhichModeCardsAreHeardAndAnswered() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Which Mode"].click()
        // The deck is in an order of the day: by ear, on a home and sound
        // drawn for the showing, or what makes a mode
        let prompt = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@ OR value BEGINSWITH %@ OR label BEGINSWITH %@"
                    + " OR label BEGINSWITH %@",
                "Listen: a drone on ", "Which mode is ", "Listen: a drone on ", "Which mode is "))
        XCTAssertTrue(prompt.firstMatch.waitForExistence(timeout: 5))

        // Act
        app.buttons["Play the Sound"].click()
        app.buttons["Show Answer"].click()

        // Assert: a mode, with its home when heard, on the card (the
        // home's draw is the unit tests')
        let modes = "(Dorian|Mixolydian|Phrygian|Lydian|Ionian|Aeolian)"
        let named = "([A-G][♯♭]? \(modes): .*)|Lydian|Mixolydian|Dorian|Phrygian|Locrian"
        let answer = app.groups["Flash card"].staticTexts.matching(
            NSPredicate(format: "value MATCHES %@ OR label MATCHES %@", named, named))
        XCTAssertTrue(answer.firstMatch.waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }
}
