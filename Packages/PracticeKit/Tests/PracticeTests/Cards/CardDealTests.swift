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

    /// A card about G major, due again: "What is the key signature of G
    /// major?", and one about D major.
    private static let gMajorsSignature = "keySignatures-G major"
    private static let dMajorsSignature = "keySignatures-D major"

    /// The cards each id names, due Monday: answered three days before in
    /// the box that comes back every three days.
    private static func dueOnMonday(_ ids: [String]) -> [String: Leitner.Standing] {
        Dictionary(uniqueKeysWithValues: ids.map { ($0, answered(3, box: 2)) })
    }

    @Test func aDueCardThePageAnswersIsHeldBack() throws {
        // Arrange: G major's and D major's signatures, both due
        let due = Self.dueOnMonday([Self.gMajorsSignature, Self.dMajorsSignature])

        // Act: due beside G major, whose page writes its own signature
        let cards = CardDeck.due.cards(
            beside: Self.gMajor, dealtOn: Self.monday, dealt: due, standings: due,
            now: Self.monday)

        // Assert: D major's asked; G major's held back
        #expect(cards.map(\.id) == [Self.dMajorsSignature])
        let held = CardDeck.heldBack(beside: Self.gMajor, standings: due, now: Self.monday)
        #expect(held.map(\.id) == [Self.gMajorsSignature])
    }

    @Test func aDueCardTheNeckNamesIsStillAsked() throws {
        // Arrange: the Fretboard card whose answer is G, due
        let due = Self.dueOnMonday(["fretboard-6-3"])

        // Act: due beside G major, whose home chord is also G
        let cards = CardDeck.due.cards(
            beside: Self.gMajor, dealtOn: Self.monday, dealt: due, standings: due,
            now: Self.monday)

        // Assert: a note, not the chord the page shows
        #expect(cards.map(\.id) == ["fretboard-6-3"])
    }

    @Test func aDueCardAboutTheModeShownIsHeldBack() throws {
        // Arrange: a card about G Mixolydian, due
        let gMixolydian = ModalScale(home: PitchClass(7), mode: .mixolydian)
        let its = try #require(Cards.about(gMixolydian).first)
        let due = Self.dueOnMonday([its.id])

        // Act: due beside G Mixolydian, which the page shows
        let cards = CardDeck.due.cards(
            beside: .modes(gMixolydian), dealtOn: Self.monday, dealt: due, standings: due,
            now: Self.monday)

        // Assert
        #expect(cards.isEmpty)
    }

    @Test func aDueCardHeldBackIsAskedOnceThePageTurns() throws {
        // Arrange: only G major's signature due, held back beside G major
        let due = Self.dueOnMonday([Self.gMajorsSignature])
        let deal = Self.deal(.due, standings: due)
        let dMajor = TheoryPage.keys(Key(PitchClass(2)))

        // Act
        let turned = deal.turningThePage(to: dMajor, standings: .read(due), now: Self.monday)

        // Assert
        #expect(deal.face == .empty)
        #expect(turned.face.card?.id == Self.gMajorsSignature)
    }

    @Test func aDueQuestionThePageTurnsToGivesWayToTheNext() throws {
        // Arrange: G major's and D major's signatures due beside C major,
        // G major's asked first
        let due = Self.dueOnMonday([Self.gMajorsSignature, Self.dMajorsSignature])
        let cMajor = TheoryPage.keys(Key(PitchClass(0)))
        let deal = CardDeal.deal(
            .due, beside: cMajor, standings: .read(due), on: Self.monday, hearing: Self.onA)
        let asked = try #require(deal.face.card)
        let page = asked.id == Self.gMajorsSignature ? Self.gMajor : .keys(Key(PitchClass(2)))

        // Act: the page turns to the key it asks about
        let turned = deal.turningThePage(to: page, standings: .read(due), now: Self.monday)

        // Assert: the other card asked, as the page now answers this one
        #expect(turned.face.card != nil)
        #expect(turned.face.card?.id != asked.id)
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

        // Assert: A major's first card, its question, counted from 1 again
        #expect(turned.position == 0)
        #expect(turned.place?.number == 1)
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

    @Test(arguments: [CardDeck.fifthUp, .modes, .fretboard, .chordNotes, .intervals])
    func aDeckEndsAfterItsLastCardInsteadOfStartingAgain(_ deck: CardDeck) throws {
        // Arrange
        var deal = Self.deal(deck)
        let count = try #require(deal.place?.count)

        // Act: every card answered once
        for _ in 0..<count {
            deal = try deal.turned().answered(
                beside: Self.gMajor, standings: .read([:]), now: Self.monday, hearing: Self.onA)
        }

        // Assert: no card asked again, and no place to say
        #expect(deal.face == .allAsked(count: count))
        #expect(deal.place == nil)
        #expect(throws: CardDeal.Refusal.noQuestion) { try deal.turned() }
    }

    @Test func eachCardSaysWhereItStandsInItsDeck() throws {
        // Arrange
        let first = Self.deal(.intervals)

        // Act
        let turned = try first.turned()
        let second = try turned.answered(
            beside: Self.gMajor, standings: .read([:]), now: Self.monday, hearing: Self.onA)

        // Assert: 1 of the deck, its answer showing too, then 2
        let count = Self.intervals.count
        #expect(first.place == CardDeal.Place(number: 1, count: count))
        #expect(turned.place == first.place)
        #expect(second.place == CardDeal.Place(number: 2, count: count))
    }

    @Test func dueCountsTheCardsAnsweredWithThoseLeft() throws {
        // Arrange: two cards missed yesterday, the first asked and turned
        let standings = [
            Self.intervals[0].id: Self.answered(1, box: 1),
            Self.intervals[1].id: Self.answered(1, box: 1),
        ]
        let deal = try Self.deal(.due, standings: standings).turned()
        let asked = try #require(deal.face.card)
        var after = standings
        after[asked.id] = Self.answered(0, box: 2)

        // Act: answered, so it leaves the deck
        let next = try deal.answered(
            beside: Self.gMajor, standings: .read(after), now: Self.monday, hearing: Self.onA)

        // Assert: still of 2, not 1 of 1
        #expect(deal.place == CardDeal.Place(number: 1, count: 2))
        #expect(next.place == CardDeal.Place(number: 2, count: 2))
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
