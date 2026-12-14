import Foundation
import Practice
import Testing
import Theory

/// The flash card on the table: dealt, its answer shown, answered, and the
/// Theory page turned under it.
struct CardDealTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let gMajor = TheoryPage.keys(Key(PitchClass(7)))
    private static let onA = ModeHearing(home: PitchClass(9), sound: .scale)
    private static let onD = ModeHearing(home: PitchClass(2), sound: .chords)
    private static let intervals = Cards.all.filter {
        [.intervalsByEar, .intervalSizes].contains($0.deck)
    }

    /// `deck` dealt on Monday beside G major, the person's cards standing
    /// as `standings`.
    private static func deal(
        _ deck: CardDeck, standings: [String: Leitner.Standing] = [:],
        hearing: ModeHearing = onA
    ) -> CardDeal {
        .deal(deck, beside: gMajor, standings: .read(standings), on: monday, hearing: hearing)
    }

    /// A card answered `days` before Monday, now in `box`.
    private static func answered(_ days: Double, box: Int) -> Leitner.Standing {
        Leitner.Standing(box: box, reviewed: monday - days * 86_400)
    }

    @Test func aDealAsksItsFirstCardInTheDaysOrder() {
        // Act
        let deal = Self.deal(.intervals)

        // Assert
        #expect(deal.position == 0)
        #expect(deal.face == .question(Cards.inDailyOrder(Self.intervals, on: Self.monday)[0]))
    }

    @Test(arguments: [
        (CardDeck.modes, [Card.Deck.modesByEar, .modeColors]),
        (.fretboard, [.fretboard]),
        (.chordNotes, [.majorChordNotes, .minorChordNotes]),
        (.intervals, [.intervalsByEar, .intervalSizes]),
    ])
    func eachDeckDealsEveryCardOfItsOwnAndNoOther(_ deck: CardDeck, holding: [Card.Deck]) {
        // Act
        let cards = deck.cards(
            beside: Self.gMajor, dealtOn: Self.monday, dealt: [:], standings: [:],
            now: Self.monday)

        // Assert
        let its = Cards.all.filter { holding.contains($0.deck) }
        #expect(Set(cards.map(\.id)) == Set(its.map(\.id)))
        #expect(cards.count == its.count)
    }

    @Test func theChordNotesDeckAsksItsOpenChordsFirst() {
        // Act
        let cards = CardDeck.chordNotes.cards(
            beside: Self.gMajor, dealtOn: Self.monday, dealt: [:], standings: [:],
            now: Self.monday)

        // Assert: the eight chords a beginner plays first, before the rest
        let open = ["E", "Em", "A", "Am", "D", "Dm", "G", "C"].map {
            "Which notes are in the \($0) chord?"
        }
        #expect(Set(cards.prefix(8).map(\.prompt)) == Set(open))
    }

    @Test func aDueDeckWithNothingDueShowsNoCard() {
        // Act: one card answered today, due again tomorrow
        let deal = Self.deal(.due, standings: [Self.intervals[0].id: Self.answered(0, box: 1)])

        // Assert
        #expect(deal.face == .empty)
    }

    @Test func theDueDeckAsksTheCardMissedLatelyFirst() {
        // Arrange: one in the weekly box a week ago, one missed yesterday
        let (weekly, missed) = (Self.intervals[0], Self.intervals[1])
        let standings = [
            weekly.id: Self.answered(7, box: 3), missed.id: Self.answered(1, box: 1),
        ]

        // Act
        let deal = Self.deal(.due, standings: standings)

        // Assert
        #expect(deal.face == .question(missed))
    }

    @Test func showingTheAnswerTurnsTheCardAsked() throws {
        // Arrange
        let deal = Self.deal(.intervals)
        let asked = try #require(deal.face.card)

        // Act
        let turned = try deal.turned()

        // Assert
        #expect(turned.face == .answer(asked))
    }

    @Test func showAnswerNeedsAQuestion() throws {
        // Arrange
        let turned = try Self.deal(.intervals).turned()

        // Act & Assert
        #expect(throws: CardDeal.Refusal.noQuestion) { try turned.turned() }
        #expect(throws: CardDeal.Refusal.noQuestion) { try Self.deal(.due).turned() }
    }

    @Test func anAnswerNeedsTheAnswerShowing() {
        // Arrange
        let asking = Self.deal(.intervals)

        // Act & Assert
        #expect(throws: CardDeal.Refusal.noAnswer) {
            try asking.answered(
                beside: Self.gMajor, standings: .read([:]), now: Self.monday, hearing: Self.onA)
        }
    }

    @Test(arguments: [CardDeck.modes, .fretboard, .chordNotes, .intervals])
    func anAnsweredCardGivesWayToTheNext(_ deck: CardDeck) throws {
        // Arrange
        let deal = try Self.deal(deck).turned()
        let order = deck.cards(
            beside: Self.gMajor, dealtOn: Self.monday, dealt: [:], standings: [:],
            now: Self.monday)

        // Act
        let next = try deal.answered(
            beside: Self.gMajor, standings: .read([:]), now: Self.monday, hearing: Self.onA)

        // Assert
        #expect(next.position == 1)
        #expect(next.face == .question(Cards.heard(order[1], as: Self.onA)))
    }

    @Test func aDueCardAnsweredLeavesTheDeckForTheNextInItsPlace() throws {
        // Arrange: two cards missed yesterday, the first asked and turned
        let standings = [
            Self.intervals[0].id: Self.answered(1, box: 1),
            Self.intervals[1].id: Self.answered(1, box: 1),
        ]
        let deal = try Self.deal(.due, standings: standings).turned()
        let asked = try #require(deal.face.card)
        let other = try #require(Self.intervals.prefix(2).first { $0 != asked })
        var after = standings
        after[asked.id] = Self.answered(0, box: 2)

        // Act
        let next = try deal.answered(
            beside: Self.gMajor, standings: .read(after), now: Self.monday, hearing: Self.onA)

        // Assert: the same place, the other card
        #expect(next.position == 0)
        #expect(next.face == .question(other))
    }

    @Test func theFretboardKeepsTheOrderItWasDealtIn() throws {
        // Arrange: all new as dealt, its first asked and turned
        let deal = try Self.deal(.fretboard).turned()
        let dealtOrder = Leitner.studyOrder(
            Cards.fretboardInDailyOrder(on: Self.monday), standings: [:], now: Self.monday)
        let after = [dealtOrder[0].id: Self.answered(0, box: 2)]

        // Act: answered, which moves it behind the new cards now
        let next = try deal.answered(
            beside: Self.gMajor, standings: .read(after), now: Self.monday, hearing: Self.onA)

        // Assert: the second as dealt, not the third
        #expect(next.face == .question(dealtOrder[1]))
    }

    @Test func aFifthUpStartsAgainAsThePageTurns() throws {
        // Arrange: G major's card a fifth up answered once, the next turned
        let first = try Self.deal(.fifthUp).turned()
        let deal = try first.answered(
            beside: Self.gMajor, standings: .read([:]), now: Self.monday, hearing: Self.onA
        ).turned()
        let dMajor = TheoryPage.keys(Key(PitchClass(2)))

        // Act
        let turned = deal.turningThePage(to: dMajor, standings: .read([:]), now: Self.monday)

        // Assert: A major's first card, its question
        #expect(turned.position == 0)
        let aMajor = Cards.about(Key(PitchClass(9)), besides: Key(PitchClass(2)))
        #expect(turned.face == .question(aMajor[0]))
    }

    @Test func aFifthUpBesideAModeAsksAboutTheModeAFifthUp() {
        // Arrange
        let gMixolydian = TheoryPage.modes(ModalScale(home: PitchClass(7), mode: .mixolydian))

        // Act
        let deal = CardDeal.deal(
            .fifthUp, beside: gMixolydian, standings: .read([:]), on: Self.monday,
            hearing: Self.onA)

        // Assert: D Mixolydian's, so the answer isn't on the page
        #expect(
            deal.face.card?.prompt == "Which note makes D Mixolydian different from D major?")
    }

    @Test(arguments: [CardDeck.modes, .fretboard, .chordNotes, .intervals])
    func anotherDeckStaysAsThePageTurns(_ deck: CardDeck) throws {
        // Arrange: its answer showing
        let deal = try Self.deal(deck).turned()

        // Act
        let turned = deal.turningThePage(
            to: .modes(ModalScale(home: PitchClass(7), mode: .mixolydian)), standings: .read([:]),
            now: Self.monday)

        // Assert
        #expect(turned == deal)
    }

    @Test func aWhichModeCardIsHeardAsDealtUntilAnswered() throws {
        // Arrange
        let deal = try Self.deal(.modes, hearing: Self.onA).turned()
        let order = Cards.inDailyOrder(Cards.modes, on: Self.monday)

        // Act
        let next = try deal.answered(
            beside: Self.gMajor, standings: .read([:]), now: Self.monday, hearing: Self.onD)

        // Assert: the answer on A, the next question on D
        #expect(deal.face == .answer(Cards.heard(order[0], as: Self.onA)))
        #expect(next.face == .question(Cards.heard(order[1], as: Self.onD)))
    }
}
