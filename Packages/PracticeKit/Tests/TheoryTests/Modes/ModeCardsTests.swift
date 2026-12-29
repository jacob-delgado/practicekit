import Testing
import Theory

struct ModeCardsTests {
    private static func answer(to prompt: String) -> String? {
        Cards.all.first { $0.prompt == prompt }?.answer
    }

    @Test(arguments: [
        ("Which note makes D Mixolydian different from D major?", "C instead of C♯ (the ♭7)"),
        (
            "Which notes make B Locrian different from B minor?",
            "C instead of C♯ (the ♭2) and F instead of F♯ (the ♭5)"
        ),
        ("What is D Ionian better known as?", "D major"),
        ("What is B Aeolian better known as?", "B natural minor"),
        ("D Mixolydian has the same notes as which major key?", "G major"),
        ("E♭ Lydian has the same notes as which major key?", "B♭ major"),
        ("Home D, chords D – C. Which mode?", "D Mixolydian: the C chord holds C, the ♭7."),
        ("Home B, chords Bdim – C. Which mode?", "B Locrian: its home chord, Bdim, is diminished."),
        ("Home G, chords G – C – D. Which mode?", "G Ionian: plain major."),
        ("Which mode is major with a raised 4th (♯4)?", "Lydian"),
        ("Which mode is major with a flat 7th (♭7)?", "Mixolydian"),
        ("Which mode is minor with a raised 6th (♮6)?", "Dorian"),
        ("Which mode is minor with a flat 2nd (♭2) and a flat 5th (♭5)?", "Locrian"),
    ])
    func aModeCardSaysTheRightThing(prompt: String, answer: String) {
        // Act & Assert
        #expect(Self.answer(to: prompt) == answer)
    }

    @Test func anEarCardPlaysTheScaleOverADroneOnHome() throws {
        // Act
        let dorian = try #require(
            Cards.all.first { $0.deck == .modesByEar && $0.answer.hasPrefix("A Dorian") })

        // Assert: A3 up to A4, with F♯
        #expect(dorian.prompt == "Listen: a drone on A, then a scale over it. Which mode?")
        #expect(dorian.answer == "A Dorian: minor with F♯, the raised 6th")
        #expect(dorian.sound == .overDrone([57, 59, 60, 62, 64, 66, 67, 69]))
    }

    @Test func everyWhichModeCardIsOnOneHomeSoOnlyTheEarCanTell() {
        // Act
        let byEar = Cards.all.filter { $0.deck == .modesByEar }

        // Assert: one question for six answers, A Dorian to A minor
        #expect(
            Set(byEar.map(\.prompt)) == ["Listen: a drone on A, then a scale over it. Which mode?"])
        #expect(byEar.count == 6)
        #expect(byEar.allSatisfy { $0.answer.hasPrefix("A ") })
    }

    @Test func theChordsCardPlaysTheBackingChordsInTurn() throws {
        // Act
        let card = try #require(
            Cards.all.first { $0.prompt == "Home D, chords D – C. Which mode?" })

        // Assert
        #expect(card.sound == .progression([[50, 54, 57], [48, 52, 55]]))
    }

    @Test func aModesOwnCardsAskAboutItAlone() {
        // Act
        let cards = Cards.about(ModalScale(home: PitchClass(2), mode: .mixolydian))

        // Assert
        #expect(
            cards.map(\.prompt) == [
                "Which note makes D Mixolydian different from D major?",
                "D Mixolydian has the same notes as which major key?",
                "Home D, chords D – C. Which mode?",
                "Which notes are in D Mixolydian?",
                "D Mixolydian grows from which pentatonic, adding which notes?",
                "On the low E string, D is at fret 10. Where is C, the ♭7 that makes D Mixolydian?",
            ])
        #expect(cards[3].answer == "D E F♯ G A B C")
        #expect(cards[4].answer == "D major pentatonic, adding G and C")
    }

    @Test func everyHomeHasEachModesCardsButIonianItsOwnKey() {
        // Act
        let cards = Cards.all.filter { $0.deck == .modesOnEveryHome }
        let ionian = Cards.about(ModalScale(home: PitchClass(2), mode: .ionian))

        // Assert: 12 homes, 7 modes, 4 cards each, less Ionian's key, a
        // pentatonic each but Locrian's, whose ♭5 is in neither, and one
        // on the neck for each note that makes Dorian, Phrygian, Lydian
        // and Mixolydian, and Locrian's two
        #expect(cards.count == 12 * 7 * 4 - 12 + 12 * 6 + 12 * 6)
        #expect(
            ionian.map(\.prompt) == [
                "What is D Ionian better known as?", "Home D, chords D – G – A. Which mode?",
                "Which notes are in D Ionian?",
                "D Ionian grows from which pentatonic, adding which notes?",
            ])
    }

    @Test func theModesDeckIsByEarAndWhatMakesEach() {
        // Act
        let decks = Set(Cards.modes.map(\.deck))

        // Assert
        #expect(decks == [.modesByEar, .modeColors])
        #expect(Cards.modes.count == 6 + 5)
    }

    @Test func aKeysCardsLeaveOutTheModes() {
        // Act
        let cards = Cards.about(Key(PitchClass(7)))

        // Assert: G major's own, not D Mixolydian's, whose notes are G major's
        #expect(cards.contains { $0.prompt == "What is the key signature of G major?" })
        #expect(
            !cards.contains { [.modesByEar, .modeColors, .modesOnEveryHome].contains($0.deck) })
    }

    @Test func aKeyTheCircleWritesTheOtherWayAlsoGetsTheCirclesCards() throws {
        // Arrange: C♯ major, which the circle writes D♭; its chords are D♭'s
        let key = try #require(Key(named: "C♯"))

        // Act
        let cards = Cards.about(key)

        // Assert: its own key signature, and D♭ major's chords
        #expect(cards.contains { $0.prompt == "What is the key signature of C♯ major?" })
        #expect(cards.contains { $0.deck == .primaryChords && $0.prompt.contains("D♭ major") })
    }

    @Test func aKeysCardsBesideThePageLeaveOutWhatThePageAnswers() {
        // Arrange: G major on the page, whose cards ask about D major
        let shown = Key(PitchClass(7))

        // Act
        let cards = Cards.about(shown.neighbors.dominant, besides: shown).map(\.prompt)

        // Assert: its neighbors line says D is a fifth above G, and the
        // page is G's; what it doesn't show stays
        #expect(!cards.contains("Which key is a fifth above G major?"))
        #expect(!cards.contains("Which key is a fifth below D major?"))
        #expect(cards.contains("Which key is a fifth above D major?"))
        #expect(cards.contains("What is the key signature of D major?"))
    }

    @Test func aKeysCardsBesideThePageLeaveOutTheChordThatIsThePagesKey() {
        // Arrange: G major on the page, whose chords and title answer
        // D major's IV
        let shown = Key(PitchClass(7))

        // Act
        let cards = Cards.about(shown.neighbors.dominant, besides: shown)

        // Assert
        #expect(!cards.contains { $0.prompt == "What is the IV chord in D major?" })
        #expect(cards.contains { $0.prompt == "What is the V chord in D major?" })
    }

    @Test func aMinorKeysCardsBesideThePageLeaveOutTheChordThatIsItsHome() {
        // Arrange: E minor on the page, at G major's place, whose title and
        // i chord answer D major's ii
        let shown = Key(PitchClass(7))

        // Act
        let cards = Cards.about(shown.neighbors.dominant, besides: shown, on: .relativeMinor)

        // Assert
        #expect(!cards.contains { $0.prompt == "What is the ii chord in D major?" })
        #expect(cards.contains { $0.prompt == "What is the iii chord in D major?" })
    }

    @Test func aKeysCardsBesideThePageLeaveOutAnAnswerNamingItBesideItsOtherName() {
        // Arrange: F♯ major on the page, whose cards ask about C♯ major and
        // D♭ major, the circle's spelling
        let shown = Key(PitchClass(6))

        // Act
        let cards = Cards.about(shown.neighbors.dominant, besides: shown)

        // Assert: "G♭ major (the same notes as F♯ major)" is the page's key
        #expect(!cards.contains { $0.prompt == "Which key is a fifth below D♭ major?" })
    }

    @Test(arguments: Key.all)
    func noKeysCardsBesideThePageNameItUnderAnySpelling(shown: Key) {
        // Arrange: the page's key by every name it goes by
        let names = Set(
            [shown.name, Key(shown.tonic).name] + [shown.enharmonic?.name].compactMap(\.self))

        // Act
        let cards = Cards.about(shown.neighbors.dominant, besides: shown)

        // Assert
        let naming = cards.filter { card in
            names.contains { card.prompt.contains($0) || card.answer.contains($0) }
        }
        #expect(naming.isEmpty, "\(naming.map(\.prompt))")
    }

    @Test func aModesCardsAskWhereTheNoteThatMakesItSitsOnTheNeck() {
        // Arrange
        func answer(_ prompt: String) -> String? { Cards.all.first { $0.prompt == prompt }?.answer }

        // Act & Assert: from home on the low E string, the fret nearest it
        #expect(
            answer(
                "On the low E string, A is at fret 5. Where is F♯, the raised 6th that makes A Dorian?"
            )
                == "Fret 2, 3 frets below A")
        #expect(
            answer(
                "On the low E string, G is at fret 3. Where is F, the ♭7 that makes G Mixolydian?")
                == "Fret 1, 2 frets below G")
        #expect(
            answer(
                "On the low E string, E is the open string. Where is F, the ♭2 that makes E Phrygian?"
            )
                == "Fret 1, 1 fret above E")
        #expect(
            answer(
                "On the low E string, E is at fret 12. Where is D, the ♭7 that makes E Mixolydian?")
                == "Fret 10, 2 frets below E")
    }
}
