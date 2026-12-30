import Foundation
import Testing
import Theory

struct CardsTests {
    @Test func aFretboardCardKnowsItsPlaceOnTheNeck() throws {
        // Arrange
        let fretFive = try #require(
            Cards.all.first { $0.prompt == "Which note is fret 5 on the low E string?" })
        let openFifth = try #require(
            Cards.all.first { $0.prompt == "Which note is the open 5th string?" })
        let notTheNeck = try #require(Cards.all.first { $0.deck == .keySignatures })

        // Act & Assert
        #expect(Cards.place(of: fretFive) == FretNote(string: 6, fret: 5, finger: nil))
        #expect(Cards.place(of: openFifth) == FretNote(string: 5, fret: 0, finger: nil))
        #expect(Cards.place(of: notTheNeck) == nil)
    }

    @Test func theChordNotesDeckStartsOnTheOpenChords() {
        // Act
        let order = Cards.chordNotesInDailyOrder(on: Date(timeIntervalSince1970: 0))

        // Assert: the eight open chords a beginner plays first, then the
        // rest of the 24 triads, then the open sevenths and the rest of
        // the 12
        let open = ["E", "Em", "A", "Am", "D", "Dm", "G", "C"].map {
            "Which notes are in the \($0) chord?"
        }
        let openSevenths = ["E7", "A7", "D7", "G7", "C7", "B7"].map {
            "Which notes are in the \($0) chord?"
        }
        #expect(Set(order.prefix(8).map(\.prompt)) == Set(open))
        #expect(order.prefix(24).allSatisfy { $0.deck != .seventhChordNotes })
        #expect(Set(order.dropFirst(24).prefix(6).map(\.prompt)) == Set(openSevenths))
        #expect(order.count == 36)
    }

    /// A seventh chord's card spells its four notes as charts write them,
    /// its ♭7th named, and plays each, then the chord.
    @Test func aSeventhChordsCardSpellsItsFourNotes() throws {
        // Act
        let a7 = try #require(Cards.all.first { $0.prompt == "Which notes are in the A7 chord?" })

        // Assert
        #expect(a7.deck == .seventhChordNotes)
        #expect(a7.answer == "A C♯ E G (root, 3rd, 5th, ♭7th)")
        #expect(a7.sound == .notesThenChord([69, 73, 76, 79]))
    }

    /// The low E's eight natural notes, then the A's, where root notes are
    /// learned first; then the high e, the low E's notes again; then D and
    /// G, where the octave shapes land; then B, the one tuned apart.
    @Test func theFretboardDeckStartsOnTheLowEThenTheAString() {
        // Act
        let order = Cards.fretboardInDailyOrder(on: Date(timeIntervalSince1970: 0))

        // Assert
        let strings = order.map { $0.id.split(separator: "-")[1] }
        #expect(strings.prefix(8).allSatisfy { $0 == "6" })
        #expect(strings.dropFirst(8).prefix(8).allSatisfy { $0 == "5" })
        #expect(strings.dropFirst(16).prefix(8).allSatisfy { $0 == "1" })
        #expect(Set(strings.dropFirst(24).prefix(16)) == ["4", "3"])
        #expect(strings.dropFirst(40).allSatisfy { $0 == "2" })
        #expect(order.count == Cards.all.filter { $0.deck == .fretboard }.count)
    }

    /// Within a string, its landmarks first: the open string, fret 12 and
    /// the dotted frets, 3, 5, 7 and 9, which the rest are counted from.
    @Test func aStringsNewCardsStartAtItsLandmarks() {
        // Arrange
        let landmarks: Set = [0, 3, 5, 7, 9, 12]

        // Act
        let order = Cards.fretboardInDailyOrder(on: Date(timeIntervalSince1970: 0))

        // Assert: in each group of strings, no landmark after another fret
        let places = order.compactMap(Cards.place(of:))
        for group in [[6], [5], [1], [4, 3], [2]] {
            let frets = places.filter { group.contains($0.string) }.map(\.fret)
            let firstOther = frets.firstIndex { !landmarks.contains($0) } ?? frets.endIndex
            #expect(
                frets[firstOther...].allSatisfy { !landmarks.contains($0) }, "\(group): \(frets)")
            #expect(firstOther > 0)
        }
    }

    /// A Fretboard card's answer counts up to it, a fret a half step,
    /// from the nearest landmark below with a natural note: the open
    /// string or a dotted fret, as a teacher counts it, each note at its
    /// fret, as a bare "(4)" read as a degree, a full stop at its end as
    /// where a sentence follows it. Fret 12 is the open string's note
    /// again, and an open string counts nothing.
    @Test(arguments: [
        (
            "fret 3 on the low E string",
            "From the open string, E: F (fret 1), F♯ (fret 2), G (fret 3)."
        ),
        ("fret 8 on the low E string", "From fret 7, B: C (fret 8)."),
        ("fret 10 on the low E string", "From fret 7, B: C (fret 8), C♯ (fret 9), D (fret 10)."),
        ("fret 2 on the G string", "From the open string, G: G♯ (fret 1), A (fret 2)."),
        ("fret 12 on the A string", "Fret 12 is the open string's A, an octave up."),
    ])
    func aFretboardCardsAnswerCountsUpFromALandmark(place: String, explanation: String) throws {
        // Act
        let card = try #require(Cards.all.first { $0.prompt == "Which note is \(place)?" })

        // Assert
        #expect(card.explanation == explanation)
    }

    /// The note a string is tuned to, the next thinner string's open note, says
    /// so: fret 5, or fret 4 on the G string, under the B.
    @Test(arguments: [
        (
            "fret 5 on the low E string",
            "From fret 3, G: G♯ (fret 4), A (fret 5). It’s the next thinner string’s open note, as you tune."
        ),
        (
            "fret 4 on the G string",
            "From the open string, G: G♯ (fret 1), A (fret 2), A♯ (fret 3), B (fret 4). It’s the next thinner string’s open note, as you tune."
        ),
        (
            "fret 5 on the high E string",
            "From fret 3, G: G♯ (fret 4), A (fret 5). The same as the low E string, two octaves up."
        ),
    ])
    func theNoteATuningMatchesIsSaid(place: String, explanation: String) throws {
        // Act
        let card = try #require(Cards.all.first { $0.prompt == "Which note is \(place)?" })

        // Assert
        #expect(card.explanation == explanation)
    }

    /// The high E string's notes are the low E string's, which the deck
    /// asks first, and each of its cards says so.
    @Test func theHighEStringsCardsSayTheyRepeatTheLowEStrings() throws {
        // Arrange
        let highE = Cards.all.filter { $0.deck == .fretboard && $0.id.hasPrefix("fretboard-1-") }
        let open = try #require(highE.first { $0.id == "fretboard-1-0" })

        // Act
        let said = highE.compactMap(\.explanation)

        // Assert
        #expect(open.explanation == "The same as the low E string, two octaves up.")
        #expect(said.count == highE.count)
        #expect(said.allSatisfy { $0.hasSuffix("The same as the low E string, two octaves up.") })
    }

    /// A chord in a key is found by counting up its scale, so its card
    /// counts up to the answer; by ear, an interval is the start of the
    /// tune lesson 3 gives it, and its size in frets.
    @Test(arguments: [
        ("primaryChords-D major-3", "D E F♯ G: the 4th note of D major"),
        ("primaryChords-D major-4", "D E F♯ G A: the 5th note of D major"),
        ("minorChords-D major-5", "D E F♯ G A B: the 6th note of D major"),
        ("intervalsByEar-7-57", "7 frets: the leap that starts “Twinkle, Twinkle, Little Star”"),
        ("intervalsByEar-5-64", "5 frets: the first two notes of “Here Comes the Bride”"),
        ("intervalsByEar-4-57", "4 frets: the first two notes of “When the Saints Go Marching In”"),
        ("intervalsByEar-3-57", "3 frets: the first two notes of “Greensleeves”"),
        ("intervalsByEar-8-57", "8 frets"),
        ("intervalsByEar-1-57", "1 fret"),
    ])
    func aCardShowsHowItsAnswerIsFound(id: String, explanation: String) throws {
        // Act
        let card = try #require(Cards.all.first { $0.id == id })

        // Assert
        #expect(card.explanation == explanation)
    }

    /// The decks whose answer says it all show it alone.
    @Test func onlyACardWithWorkingToShowExplainsItsAnswer() throws {
        // Arrange
        let explained: Set<Card.Deck> = [.fretboard, .primaryChords, .minorChords, .intervalsByEar]

        // Act
        let open = try #require(
            Cards.all.first { $0.prompt == "Which note is the open 5th string?" })
        let rest = Cards.all.filter { !explained.contains($0.deck) }

        // Assert
        #expect(open.explanation == nil)
        #expect(rest.allSatisfy { $0.explanation == nil })
    }

    /// The seventh chords asked are the dominant sevenths a beginner
    /// meets first, as the Keys row's Sevenths shows four kinds; the
    /// deck is named for them, its cards' IDs unchanged.
    @Test func theSeventhChordsDeckIsNamedForTheChordsItAsks() throws {
        // Act
        let sevenths = Cards.all.filter { $0.deck == .seventhChordNotes }

        // Assert
        #expect(Card.Deck.seventhChordNotes.rawValue == "Notes in 7 chords (E7, A7…)")
        #expect(sevenths.allSatisfy { $0.id.hasPrefix("seventhChordNotes-") })
        #expect(sevenths.allSatisfy { $0.prompt.hasSuffix("7 chord?") })
    }

    /// A Chord Notes card plays what it asks, the root, 3rd and 5th one by
    /// one, then the chord they make, as a teacher plays it.
    @Test(arguments: [("D", [62, 66, 69]), ("Am", [69, 72, 76])])
    func aChordNotesCardPlaysEachNoteThenTheChord(chord: String, notes: [Int]) throws {
        // Act
        let card = try #require(
            Cards.all.first { $0.prompt == "Which notes are in the \(chord) chord?" })

        // Assert
        #expect(card.sound == .notesThenChord(notes))
    }

    /// The cards answered by ear play as they appear: Intervals by ear
    /// and Which Mode. The rest are read, their sound an aid.
    @Test func onlyTheEarDecksAreHeard() {
        // Act
        let heard = Card.Deck.allCases.filter(\.isHeard)

        // Assert
        #expect(heard == [.intervalsByEar, .modesByEar])
    }

    @Test func everyCardIsUniqueAndEveryDeckHasCards() {
        // Act
        let cards = Cards.all

        // Assert
        #expect(Set(cards.map(\.id)).count == cards.count)
        #expect(Set(cards.map(\.deck)) == Set(Card.Deck.allCases))
        #expect(cards.count == 728)
    }

    @Test func everyCardHasAPromptAnAnswerAndASound() {
        // Act & Assert
        #expect(
            Cards.all.allSatisfy { !$0.prompt.isEmpty && !$0.answer.isEmpty && $0.sound != nil })
    }

    @Test func aFewCardsSayTheRightThing() throws {
        // Arrange
        func answer(_ prompt: String) -> String? { Cards.all.first { $0.prompt == prompt }?.answer }

        // Act & Assert
        #expect(answer("Which note is fret 5 on the low E string?") == "A")
        #expect(answer("What is the key signature of D major?") == "2 sharps: F♯, C♯")
        #expect(answer("What is the key signature of F major?") == "1 flat: B♭")
        #expect(answer("What is the relative minor of C major?") == "A minor")
        #expect(answer("What is the V chord in G major?") == "D")
        #expect(answer("What is the IV chord in F major?") == "B♭")
        #expect(answer("Which notes are in the Am chord?") == "A C E (root, ♭3rd, 5th)")
        #expect(answer("Which notes are in the D chord?") == "D F♯ A (root, 3rd, 5th)")
        #expect(answer("Which notes are in the A major scale?") == "A B C♯ D E F♯ G♯")
        #expect(answer("How many half steps (frets) are in a perfect fifth?") == "7 (7 frets)")
        #expect(answer("How many half steps (frets) are in a minor second?") == "1 (1 fret)")
        #expect(answer("Which key is a fifth above D major?") == "A major")
    }

    @Test func anOpenStringsCardNeverNamesItsAnswer() {
        // Arrange
        let open = Cards.all.filter { $0.deck == .fretboard && $0.prompt.contains("open") }

        // Act & Assert: "the open 6th string (the thickest)", never "low E"
        #expect(open.count == 6)
        #expect(open.allSatisfy { !$0.prompt.contains($0.answer) })
        #expect(
            open.map(\.prompt).contains("Which note is the open 6th string (the thickest)?"))
    }

    @Test func theFretboardDeckRunsToTheTwelfthFret() {
        // Act
        let twelfth = Cards.all.filter {
            $0.deck == .fretboard && $0.prompt.hasPrefix("Which note is fret 12 ")
        }

        // Assert: an octave above each open string
        #expect(twelfth.map(\.answer) == ["E", "B", "G", "D", "A", "E"])
    }

    @Test func aDaysOrderIsTheSameAllDayAndNotTheWrittenOne() throws {
        // Arrange
        let deck = Cards.all.filter { $0.deck == .fretboard }
        let calendar = Calendar(identifier: .gregorian)
        let morning = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 8)))
        let evening = morning.addingTimeInterval(12 * 3600)
        let nextDay = morning.addingTimeInterval(24 * 3600)

        // Act
        let first = Cards.inDailyOrder(deck, on: morning, calendar: calendar)
        let later = Cards.inDailyOrder(deck, on: evening, calendar: calendar)
        let tomorrow = Cards.inDailyOrder(deck, on: nextDay, calendar: calendar)

        // Assert
        #expect(first.map(\.id) == later.map(\.id))
        #expect(Set(first.map(\.id)) == Set(deck.map(\.id)))
        #expect(first.map(\.id) != deck.map(\.id))
        #expect(first.map(\.id) != tomorrow.map(\.id))
    }

    /// The set is reviewed before shipping (docs/design.md, Open questions), so
    /// docs/card-set.md lists it; this keeps the list and the generator equal.
    @Test func theReviewedListMatchesTheGenerator() throws {
        // Arrange
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = root.appending(path: "docs/card-set.md")

        // Act
        let expected = CardSetDocument.markdown(Cards.all)
        if ProcessInfo.processInfo.environment["PRACTICEKIT_WRITE_CARD_SET"] != nil {
            try expected.write(to: file, atomically: true, encoding: .utf8)
        }

        // Assert
        #expect(try String(contentsOf: file, encoding: .utf8) == expected)
    }

    @Test func everyCardIsFoundByItsIDAndARetiredOneIsNot() {
        // Act & Assert: a Which Mode card once on D is now on A
        #expect(Cards.all.allSatisfy { Cards.ids.contains($0.id) })
        #expect(!Cards.ids.contains("modesByEar-2-mixolydian"))
    }

    /// "What is the I chord in D major?" answered itself, "D": a key's I
    /// chord is the key's own, which no card for each key teaches. The
    /// deck asks IV and V, and is named so.
    @Test func noCardAsksAKeysIChord() {
        // Act
        let primary = Cards.all.filter { $0.deck == .primaryChords }

        // Assert
        #expect(!Cards.all.contains { $0.prompt.hasPrefix("What is the I chord") })
        #expect(!Cards.ids.contains("primaryChords-D major-0"))
        #expect(primary.count == 24)
        #expect(Card.Deck.primaryChords.rawValue == "IV and V in each key")
    }
}

/// docs/card-set.md: every generated card, deck by deck, for review.
enum CardSetDocument {
    static func markdown(_ cards: [Card]) -> String {
        var lines = [
            "# Flash card set", "",
            "Generated by `Cards.all` in `Packages/PracticeKit/Sources/Theory/Cards.swift`;",
            "`CardsTests` fails when this list and the generator differ. To rewrite it,",
            "run the tests with `PRACTICEKIT_WRITE_CARD_SET=1`.", "",
            "\(cards.count) cards in \(Card.Deck.allCases.count) decks.",
        ]
        for deck in Card.Deck.allCases {
            let inDeck = cards.filter { $0.deck == deck }
            lines += ["", "## \(deck.rawValue) (\(inDeck.count))", ""]
            // A third column where the deck's cards explain their answers.
            if inDeck.contains(where: { $0.explanation != nil }) {
                lines += ["| Prompt | Answer | Under the answer |", "| --- | --- | --- |"]
                lines += inDeck.map { "| \($0.prompt) | \($0.answer) | \($0.explanation ?? "") |" }
            } else {
                lines += ["| Prompt | Answer |", "| --- | --- |"]
                lines += inDeck.map { "| \($0.prompt) | \($0.answer) |" }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
