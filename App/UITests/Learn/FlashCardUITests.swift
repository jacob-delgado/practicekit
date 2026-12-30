import XCTest

/// The Learn page's flash card: its decks and its keys.
final class FlashCardUITests: UITestCase {
    /// Along the way, each button's help tag names the key that presses
    /// it.
    @MainActor
    func testAFlashCardIsAnsweredFromTheKeyboard() throws {
        // Arrange
        let app = openLearn()
        let neck = { (text: String) in
            app.images.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", text, text)
            ).firstMatch
        }
        // The card's neck once answered; the page has a neck of its own,
        // also "Fretboard: …".
        let answered = app.images.matching(
            NSPredicate(
                format: "label ENDSWITH %@ OR value ENDSWITH %@",
                ", at the place the card asked about", ", at the place the card asked about")
        ).firstMatch

        // Act: open the Fretboard deck
        app.chooseDeck("Fretboard")

        // Assert: its question, its place alone on the neck, its note
        // hidden, and lesson 1's natural notes nameless meanwhile
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5))
        XCTAssertTrue(neck("Fretboard: the place the card asks about").appears(within: 5))
        XCTAssertFalse(answered.exists)
        XCTAssertTrue(
            neck("Fretboard: the natural notes, frets 0 to 12, their names hidden").exists,
            "lesson 1's neck answers no card")

        // Act: the pointer over Show Answer
        let showAnswer = app.buttons["Show Answer"]
        showAnswer.hover()

        // Assert: its help tag names its key, as the card does beside it
        XCTAssertTrue(
            app.showsHelpTag(of: showAnswer, saying: "Show Answer (Return)", within: 5),
            "Show Answer's help tag, Show Answer (Return)")

        // Act: Return shows the answer
        app.typeKey(.return, modifierFlags: [])

        // Assert: the answer, counted up from a landmark, its note named
        // at its place, and lesson 1's names back
        XCTAssertTrue(app.buttons["I Knew It"].appears(within: 5))
        let counted = Self.countedUp(in: app)
        let asked = Self.fretboardPrompt(in: app)
        // The day's order may deal the open string first, which counts
        // nothing; then the next card, which counts, is checked below.
        let askedTheOpenString = asked.hasPrefix("Which note is the open")
        XCTAssertEqual(
            counted.firstMatch.exists, !askedTheOpenString,
            "the answer to \"\(asked)\" counted up from a landmark, unless the open string")
        XCTAssertTrue(
            neck("Fretboard: the place the card asks about").disappears(within: 5))
        XCTAssertTrue(answered.appears(within: 5))
        XCTAssertTrue(neck("Fretboard: the natural notes, frets 0 to 12; E to F").exists)

        // Act: the pointer over Not Yet
        let notYet = app.buttons["Not Yet"]
        notYet.hover()

        // Assert: its help tag names its key
        XCTAssertTrue(
            app.showsHelpTag(of: notYet, saying: "Not Yet (Delete)", within: 5),
            "Not Yet's help tag, Not Yet (Delete)")

        // Act: Return means I knew it
        app.typeKey(.return, modifierFlags: [])

        // Assert: on to the next card
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5))

        // Act: after the open string, Return shows a card's answer that
        // counts
        guard askedTheOpenString else { return }
        app.typeKey(.return, modifierFlags: [])

        // Assert: counted up from a landmark
        XCTAssertTrue(
            counted.firstMatch.appears(within: 5),
            "the low E string's next landmark counted up from one below it")
    }

    @MainActor
    func testANewPersonStartsOnTheFretboardOnReturn() throws {
        // Arrange: a new library, where no card has been answered
        let app = openLearn()
        let start = app.buttons["Start Fretboard Cards"]
        XCTAssertTrue(start.appears(within: 5))

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert: the Fretboard deck, its first card from the low E string
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5), "a Fretboard card asked")
        XCTAssertTrue(app.radioButtons["Fretboard"].isSelected, "the Fretboard deck chosen")
        XCTAssertTrue(
            app.staticTexts["Fretboard: 0 of 48 learned"].exists, "how much of the deck is learned")

        // Assert: the decks in the order a beginner meets them, Which Mode
        // last, side by side or one above the other
        let decks = ["Due", "Fretboard", "Chord Notes", "Intervals", "Which Mode"].map {
            app.radioButtons[$0].frame
        }
        for (earlier, later) in zip(decks, decks.dropFirst()) {
            let sameRow = abs(earlier.midY - later.midY) < 2
            XCTAssertTrue(
                sameRow ? earlier.midX < later.midX : earlier.midY < later.midY,
                "the decks in a beginner's order: \(decks)")
        }
    }

    /// The Cards menu shows a card's answer and answers it; and the Chord
    /// Notes and Intervals buttons each open their own deck. Which cards a
    /// deck deals is CardDealTests'; the buttons' names are the app's.
    /// Along the way, Due, caught up, says the card missed comes back
    /// tomorrow.
    @MainActor
    func testTheCardsMenuAnswersACardAndEachDeckButtonOpensItsDeck() throws {
        // Arrange
        let app = openLearn()
        app.chooseDeck("Fretboard")
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5))
        let cards = app.menuBars.menuBarItems["Cards"]

        // Act: Cards › Show Answer
        cards.click()
        app.menuItems["Show Answer"].click()

        // Assert: the answer shown
        XCTAssertTrue(app.buttons["Not Yet"].appears(within: 5))

        // Act: Cards › Not Yet
        cards.click()
        app.menuItems["Not Yet"].click()

        // Assert: on to the next card
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5))

        // Act: the Chord Notes deck
        app.chooseDeck("Chord Notes")

        // Assert: an open chord's notes asked, not a scale's
        let chordNotes = app.staticTexts.matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH %@ AND label ENDSWITH %@) OR (value BEGINSWITH %@ AND value ENDSWITH %@)",
                "Which notes are in the", " chord?", "Which notes are in the", " chord?"))
        XCTAssertTrue(chordNotes.firstMatch.appears(within: 5))
        XCTAssertTrue(
            app.staticTexts["Chord Notes: 0 of 36 learned"].exists,
            "the 24 triads and 12 seventh chords")

        // Act: the Intervals deck
        app.chooseDeck("Intervals")

        // Assert: an interval asked, by ear or by size
        let interval = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@ OR label BEGINSWITH %@ OR value BEGINSWITH %@",
                "Which interval do you hear?", "Which interval do you hear?", "How many half steps",
                "How many half steps"))
        XCTAssertTrue(interval.firstMatch.appears(within: 5))

        // Act: the Due deck, with only the card missed today answered
        app.chooseDeck("Due")

        // Assert: nothing due, and the missed card coming back tomorrow
        XCTAssertTrue(
            app.staticTexts["1 card comes back tomorrow."].appears(within: 5),
            "the card said Not Yet to, back tomorrow")
    }

    /// A deck says where each card stands in it, and ends once each is
    /// asked, rather than start again; Go Again (Return) deals it anew.
    /// That it ends is CardDealTests'; the words and the key are the app's.
    /// Along the way, Which Mode advises the Modes lessons first, none of
    /// them done.
    @MainActor
    func testADeckCountsItsCardsAndEndsWithGoAgain() throws {
        // Arrange: the Which Mode deck, whose count doesn't follow the page
        let app = openLearn()
        app.chooseDeck("Which Mode")
        let first = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Card 1 of ", "Card 1 of ")
        ).firstMatch
        XCTAssertTrue(first.appears(within: 5), "the deck's first card")
        let advice = "Best after the Modes lessons. You can answer these now; this is only advice."
        let texts = app.groups["Flash card"].staticTexts.allElementsBoundByIndex.map {
            $0.label.isEmpty ? $0.value as? String ?? "" : $0.label
        }
        let adviceAt = try XCTUnwrap(
            texts.firstIndex(of: advice), "Which Mode advises the Modes lessons first")
        let promptAt = try XCTUnwrap(
            texts.firstIndex {
                $0.hasPrefix("Listen: a drone on ") || $0.hasPrefix("Which mode is ")
            },
            "the card's prompt")
        XCTAssertLessThan(
            promptAt, adviceAt, "the advice after the prompt, where VoiceOver reads it next")
        let place = first.label.isEmpty ? first.value as? String ?? "" : first.label
        let count = try XCTUnwrap(place.split(separator: " ").last.flatMap { Int($0) })

        // Act: each card answered by Return, Return
        for _ in 0..<count {
            app.typeKey(.return, modifierFlags: [])
            XCTAssertTrue(app.buttons["I Knew It"].appears(within: 5))
            app.typeKey(.return, modifierFlags: [])
        }

        // Assert: the end, no card asked again
        XCTAssertTrue(app.buttons["Go Again"].appears(within: 5))
        let end = "That's all \(count) Which Mode cards, each asked once."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", end, end)
            ).firstMatch.exists)
        XCTAssertFalse(app.buttons["Show Answer"].exists)

        // Act: Return goes again
        app.typeKey(.return, modifierFlags: [])

        // Assert: the deck again, from card 1
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5))
        XCTAssertTrue(first.appears(within: 5))
    }

    /// A session in the window takes the card's Return for its runs, and
    /// the Cards menu's items stay for the pointer; stopped, the card has
    /// Return back. Which keys the card gives up is `CardKeys`, the
    /// app's glue to the session's coach. Along the way, the page coming
    /// back keeps the card asked and its answer shown: the only check of
    /// `LearnModel.refresh()` reading the cards again rather than dealing
    /// anew, whose rule `CardsReadAgainTests`'
    /// `theCardAskedStaysAsTheCardsAreReadAgain` pins.
    @MainActor
    func testASessionTakesTheCardsReturnUntilItStops() throws {
        // Arrange: a session on Song A, its cold run waiting, and the
        // Fretboard deck asking in Theory and Cards
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        let sidebar = app.outlines["Songs"]
        sidebar.staticTexts["Theory and Cards"].click()
        app.chooseDeck("Fretboard")
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5))

        // Act: Return on the card
        app.typeKey(.return, modifierFlags: [])

        // Assert: the card kept its question
        XCTAssertTrue(app.buttons["I Knew It"].staysAway(for: 1), "Return didn't answer")

        // Act: back to the session
        sidebar.staticTexts["Today"].click()

        // Assert: Return played the cold run, Clean
        XCTAssertTrue(app.staticTexts["Next: 5 clean in a row"].appears(within: 5))

        // Act: Cards › Show Answer, by the pointer, on the card
        sidebar.staticTexts["Theory and Cards"].click()
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5))
        app.menuBars.menuBarItems["Cards"].click()
        app.menuItems["Show Answer"].click()

        // Assert: the menu's item shows the answer
        XCTAssertTrue(app.buttons["I Knew It"].appears(within: 5))

        // Act: the session stopped, and back to the card
        app.stopSession()
        app.sheets.buttons["Done"].click()
        sidebar.staticTexts["Theory and Cards"].click()

        // Assert: the card kept its answer as the page came back
        XCTAssertTrue(app.buttons["I Knew It"].appears(within: 5), "the answer still shown")

        // Act: Return on the card
        app.typeKey(.return, modifierFlags: [])

        // Assert: Return said I Knew It, on to the next card
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5))
    }

    /// A pedal set to Clean or Miss, with no session to take it, does
    /// what Return and Delete do on the card in front. The only check of
    /// the pedal's glue to the card, `MainWindow.mark`, whose Return is
    /// the Cards menu's (`LearnModel.pressReturn`). Not Yet and I Knew It
    /// both deal the next card, so which answer Miss gives rests on that
    /// one line, `answer(knewIt: false)`.
    @MainActor
    func testAPedalsCleanAndMissAnswerTheCardWhenNoSessionTakesThem() throws {
        // Arrange: the Fretboard deck asking
        let app = openLearn()
        app.chooseDeck("Fretboard")
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5), "the deck asking")
        let press = { (pedal: String) in
            app.menuBars.menuBarItems["File"].click()
            app.menuItems[pedal].click()
        }

        // Act: Clean
        press("Pedal: Clean")

        // Assert: the answer, as Return shows it
        XCTAssertTrue(app.buttons["I Knew It"].appears(within: 5), "Clean showed the answer")

        // Act: Miss
        press("Pedal: Miss")

        // Assert: Not Yet, on to the next card
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5), "Miss said Not Yet")

        // Act: Clean on the next card
        press("Pedal: Clean")

        // Assert: its answer
        XCTAssertTrue(app.buttons["I Knew It"].appears(within: 5), "Clean showed its answer")

        // Act: Clean again
        press("Pedal: Clean")

        // Assert: I Knew It, on to the next card
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5), "Clean said I Knew It")
    }

    /// A held key, a page turner's pedal or Return, repeats far faster
    /// than anyone answers a card: only its first press counts, as the
    /// session counts only a press. The keyboard's repeats come from the
    /// UI test menu, as a test can't hold a key.
    @MainActor
    func testAHeldPedalOrReturnAnswersOneCardOnly() throws {
        // Arrange: K set as the Clean pedal, the Fretboard deck asking
        let app = openLearn()
        app.typeKey(",", modifierFlags: .command)
        app.toolbars.buttons["Pedals"].click()
        let assign = app.buttons["Assign a pedal to Clean"]
        XCTAssertTrue(assign.appears(within: 5), "Settings' Pedals")
        assign.click()
        XCTAssertTrue(app.staticTexts["Press the pedal…"].appears(within: 5), "assigning")
        app.typeKey("k", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Press the pedal…"].disappears(within: 5), "K assigned")
        app.typeKey("w", modifierFlags: .command)
        app.chooseDeck("Fretboard")
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5), "the deck asking")
        let repeatKey = { (key: String) in
            app.menuBars.menuBarItems["File"].click()
            app.menuItems["Key Repeat: \(key)"].click()
        }

        // Act: the pedal pressed
        app.typeKey("k", modifierFlags: [])

        // Assert: the answer shows
        XCTAssertTrue(app.buttons["I Knew It"].appears(within: 5), "the pedal showed the answer")

        // Act: the pedal held
        repeatKey("K")

        // Assert: the card waits for an answer
        XCTAssertTrue(app.buttons["Show Answer"].staysAway(for: 1), "a held pedal answered")

        // Act: Return held
        repeatKey("Return")

        // Assert: the card still waits
        XCTAssertTrue(app.buttons["Show Answer"].staysAway(for: 1), "a held Return answered")
    }

    @MainActor
    func testWhichModeCardsAreHeardAndAnswered() throws {
        // Arrange
        let app = openLearn()
        app.chooseDeck("Which Mode")
        // The deck is in an order of the day: by ear, on a home and sound
        // drawn for the showing, or what makes a mode
        let prompt = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@ OR value BEGINSWITH %@ OR label BEGINSWITH %@"
                    + " OR label BEGINSWITH %@",
                "Listen: a drone on ", "Which mode is ", "Listen: a drone on ", "Which mode is "))
        XCTAssertTrue(prompt.firstMatch.appears(within: 5))

        // Act
        app.buttons["Play the Sound"].click()
        app.buttons["Show Answer"].click()

        // Assert: a mode, with its home when heard, on the card (the
        // home's draw is the unit tests')
        let modes = "(Dorian|Mixolydian|Phrygian|Lydian|Ionian|Aeolian)"
        // As VoiceOver says it, "C sharp Dorian", or as written.
        let named =
            "([A-G]([♯♭]| sharp| flat)? \(modes): .*)|Lydian|Mixolydian|Dorian|Phrygian|Locrian"
        let answer = app.groups["Flash card"].staticTexts.matching(
            NSPredicate(format: "value MATCHES %@ OR label MATCHES %@", named, named))
        XCTAssertTrue(answer.firstMatch.appears(within: 5))
        try app.auditAccessibility()
    }

    /// A Fretboard answer's line counting up from a landmark: "From fret
    /// 3, G: …", or "Fret 12 is …".
    @MainActor
    private static func countedUp(in app: XCUIApplication) -> XCUIElementQuery {
        app.staticTexts.matching(
            NSPredicate(
                format:
                    "label BEGINSWITH %@ OR value BEGINSWITH %@ OR label BEGINSWITH %@ OR value BEGINSWITH %@",
                "From ", "From ", "Fret 12 is", "Fret 12 is"))
    }

    /// The Fretboard card's question, as its label or value says it.
    @MainActor
    private static func fretboardPrompt(in app: XCUIApplication) -> String {
        let prompt = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Which note is ",
                "Which note is ")
        ).firstMatch
        return prompt.label.isEmpty ? prompt.value as? String ?? "" : prompt.label
    }
}
