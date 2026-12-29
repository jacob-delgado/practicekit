import Foundation
import Practice
import Testing
import Theory

/// The decks: what each is named for beside the page.
struct CardDeckTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let gPlace = Key(PitchClass(7))

    /// Every key card is about a major key, so beside E minor, at G's
    /// place, the deck a fifth up is D major's, and is named so.
    @Test(arguments: [
        (TheoryPage.keys(gPlace), "D major"),
        (.keys(gPlace, on: .relativeMinor), "D major"),
        (.modes(ModalScale(home: PitchClass(7), mode: .mixolydian)), "D Mixolydian"),
        // C♯ Mixolydian is a fifth above F♯ Mixolydian, but its cards,
        // one set for each home, write it D♭ Mixolydian.
        (.modes(ModalScale(home: PitchClass(6), mode: .mixolydian)), "D♭ Mixolydian"),
        (.modes(ModalScale(home: PitchClass(3), mode: .aeolian)), "B♭ Aeolian"),
    ])
    func aFifthUpIsNamedForWhatItsCardsAskAbout(_ page: TheoryPage, name: String) {
        // Act
        let named = CardDeck.fifthUpName(beside: page)
        let cards = CardDeck.fifthUp.cards(
            beside: page, dealtOn: Self.monday, dealt: [:], standings: [:], now: Self.monday)

        // Assert: every card names it
        #expect(named == name)
        #expect(!cards.isEmpty)
        #expect(cards.allSatisfy { $0.prompt.contains(name) || $0.answer.contains(name) })
    }

    /// A fifth up whose cards write it the other way, in part or all,
    /// says how, so the deck's name and its cards don't seem to disagree;
    /// none where every card writes it as the page does.
    @Test(arguments: [
        (
            TheoryPage.keys(Key(named: "C♭") ?? gPlace),
            String?("Some of these cards write it F♯ major: the same notes as G♭ major.")
        ),
        (
            .keys(Key(PitchClass(6)), on: .relativeMinor),
            "Some of these cards write it D♭ major: the same notes as C♯ major."
        ),
        (
            .modes(ModalScale(home: PitchClass(6), mode: .mixolydian)),
            "These cards write it D♭ Mixolydian: the same notes as C♯ Mixolydian."
        ),
        (.keys(gPlace), nil),
        (.modes(ModalScale(home: PitchClass(7), mode: .mixolydian)), nil),
    ])
    func aFifthUpWrittenTheOtherWaySaysHowItsCardsWriteIt(_ page: TheoryPage, note: String?) {
        // Act
        let said = CardDeck.fifthUpSpelling(beside: page)

        // Assert
        #expect(said == note)
    }

    /// Beside E minor, D major is a fifth above its relative major, not
    /// the next key clockwise from E minor, which is B minor.
    @Test(arguments: [
        (TheoryPage.keys(gPlace), "D major, the next key clockwise"),
        (.keys(gPlace, on: .relativeMinor), "D major, the major key a fifth above G major"),
        (
            .modes(ModalScale(home: PitchClass(7), mode: .mixolydian)),
            "D Mixolydian, the same mode a fifth up"
        ),
    ])
    func aFifthUpIsSaidAsWhereItIsFromThePage(_ page: TheoryPage, said: String) {
        // Act & Assert
        #expect(CardDeck.fifthUpSaid(beside: page) == said)
    }

    /// Choose Another Key turns to the first page clockwise that answers
    /// none of the cards due, so each can be asked.
    @Test(arguments: [
        (TheoryPage.keys(gPlace), TheoryPage.keys(Key(PitchClass(9)))),
        (
            .modes(ModalScale(home: PitchClass(7), mode: .mixolydian)),
            .modes(ModalScale(home: PitchClass(9), mode: .mixolydian))
        ),
    ])
    func anotherPageAnswersNoneOfTheCardsDue(_ page: TheoryPage, next: TheoryPage) throws {
        // Arrange: due today, cards about G and D, majors and Mixolydians
        let ids = ["keySignatures-G major", "keySignatures-D major"]
        let modes = [7, 2].flatMap {
            Cards.about(ModalScale(home: PitchClass($0), mode: .mixolydian))
        }
        let due = ids + modes.map(\.id)
        let standings = Dictionary(
            uniqueKeysWithValues: due.map {
                ($0, Leitner.Standing(box: 1, reviewed: Self.monday - 86_400))
            })
        try #require(Cards.all.filter { ids.contains($0.id) }.count == 2)

        // Act
        let another = CardDeck.pageAnsweringNone(
            after: page, standings: standings, now: Self.monday)

        // Assert: A, two fifths up, as D's page answers D's cards
        #expect(another == next)
    }

    /// The decks in the order a beginner meets them: what is due, then the
    /// notes on the neck, chords' notes and intervals, the first lessons'
    /// cards, then a key or mode a fifth up and telling modes apart, which
    /// build on them.
    @Test func theDecksComeInTheOrderABeginnerMeetsThem() {
        // Act
        let order = CardDeck.allCases

        // Assert
        #expect(order == [.due, .fretboard, .chordNotes, .intervals, .fifthUp, .modes])
    }

    /// A deck says how much of it is learned, a card learned once it has
    /// moved past the daily box; Due, the cards of every deck that come
    /// back today, has no set of its own to count.
    /// A deck whose cards ask what a lesson teaches advises the lesson
    /// first, never locking, until it's done: Chord Notes, Keys lesson
    /// 7's, and Which Mode, the Modes lessons'.
    @Test func aDeckAdvisesTheLessonItsCardsAskAbout() {
        // Arrange
        let modes = TheoryLesson.modes(home: PitchClass(0)).map(\.id)
        let keys = TheoryLesson.keys.map(\.id)

        // Act
        let chordNotes = CardDeck.chordNotes.advice(done: [])
        let chordNotesDone = CardDeck.chordNotes.advice(done: ["keys.chords"])
        let whichMode = CardDeck.modes.advice(done: Set(keys))
        let whichModeDone = CardDeck.modes.advice(done: Set(modes))
        let others = [CardDeck.due, .fretboard, .intervals, .fifthUp].compactMap {
            $0.advice(done: [])
        }

        // Assert
        #expect(
            chordNotes
                == "Best after Keys lesson 7, “Chords that live in a key”. You can answer these now; this is only advice."
        )
        #expect(chordNotesDone == nil)
        #expect(
            whichMode
                == "Best after the Modes lessons. You can answer these now; this is only advice.")
        #expect(whichModeDone == nil)
        #expect(others.isEmpty)
    }

    /// A card is learned in the weekly box, as Progress counts it, not
    /// once it leaves the daily one.
    @Test func aDeckCountsItsCardsLearned() throws {
        // Arrange
        let fretboard = Cards.all.filter { $0.deck == .fretboard }
        let standings = [
            fretboard[0].id: Leitner.Standing(box: 2, reviewed: Self.monday),
            fretboard[1].id: Leitner.Standing(box: 3, reviewed: Self.monday),
            fretboard[2].id: Leitner.Standing(box: 1, reviewed: Self.monday),
        ]

        // Act
        let learned = try #require(
            CardDeck.fretboard.learned(beside: .keys(Self.gPlace), standings: standings))
        let due = CardDeck.due.learned(beside: .keys(Self.gPlace), standings: standings)

        // Assert: only the weekly card
        #expect(learned.count == 1)
        #expect(learned.of == fretboard.count)
        #expect(due == nil)
    }

    /// Caught up, a person hears how many cards come back tomorrow: those
    /// answered before that aren't due today and will be then. A card due
    /// today, a new one, or one gone from the set isn't counted.
    @Test func cardsDueTomorrowAreThoseThatComeBackThen() throws {
        // Arrange: on Monday, two daily cards answered today, one card
        // due every 3 days answered Saturday, one weekly card answered
        // today, one daily card due today, and an ID the set no longer has
        let cards = Cards.all.filter { $0.deck == .fretboard }
        let saturday = try #require(
            Calendar.current.date(byAdding: .day, value: -2, to: Self.monday))
        let sunday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: Self.monday))
        let standings = [
            cards[0].id: Leitner.Standing(box: 1, reviewed: Self.monday),
            cards[1].id: Leitner.Standing(box: 1, reviewed: Self.monday),
            cards[2].id: Leitner.Standing(box: 2, reviewed: saturday),
            cards[3].id: Leitner.Standing(box: 3, reviewed: Self.monday),
            cards[4].id: Leitner.Standing(box: 1, reviewed: sunday),
            "gone-from-the-set": Leitner.Standing(box: 1, reviewed: Self.monday),
        ]

        // Act
        let tomorrow = CardDeck.dueTomorrow(standings: standings, now: Self.monday)

        // Assert
        #expect(tomorrow == 3)
    }
}
