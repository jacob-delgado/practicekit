import Foundation
import Practice
import Testing
import Theory

/// A person's flash cards that couldn't be read: no card is asked, as no
/// answer could move it between boxes, until they are read again.
struct UnreadCardsTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let gMajor = TheoryPage.keys(Key(PitchClass(7)))
    private static let onA = ModeHearing(home: PitchClass(9), sound: .scale)

    @Test(arguments: CardDeck.allCases)
    func aDeckDealtUnreadAsksNothing(_ deck: CardDeck) {
        // Act
        let deal = CardDeal.deal(
            deck, beside: Self.gMajor, standings: .unread, on: Self.monday, hearing: Self.onA)

        // Assert: not an empty deck, which would say nothing is due
        #expect(deal.face == .unread)
    }

    @Test func aCardAnsweredAsTheCardsCantBeReadAgainAsksNothing() throws {
        // Arrange
        let deal = try CardDeal.deal(
            .intervals, beside: Self.gMajor, standings: .read([:]), on: Self.monday,
            hearing: Self.onA
        ).turned()

        // Act
        let next = try deal.answered(
            knewIt: true, beside: Self.gMajor, standings: .unread, now: Self.monday,
            hearing: Self.onA)

        // Assert
        #expect(next.face == .unread)
    }

    @Test func cardsReadAgainAskTheNextCard() throws {
        // Arrange: a card answered as the cards couldn't be read again
        let unread = try CardDeal.deal(
            .intervals, beside: Self.gMajor, standings: .read([:]), on: Self.monday,
            hearing: Self.onA
        ).turned().answered(
            knewIt: true, beside: Self.gMajor, standings: .unread, now: Self.monday,
            hearing: Self.onA)
        let order = CardDeck.intervals.cards(
            beside: Self.gMajor, dealtOn: Self.monday, dealt: [:], standings: [:],
            now: Self.monday)

        // Act
        let read = unread.cardsRead(as: .read([:]), beside: Self.gMajor, now: Self.monday)

        // Assert
        #expect(read.face == .question(order[1]))
    }

    @Test func aDeckDealtUnreadIsOrderedAsReadAgain() throws {
        // Arrange: the Fretboard dealt unread; one of its cards, late in
        // the day's order, was missed yesterday
        let unread = CardDeal.deal(
            .fretboard, beside: Self.gMajor, standings: .unread, on: Self.monday,
            hearing: Self.onA)
        let missed = try #require(Cards.fretboardInDailyOrder(on: Self.monday).last)
        let standings = [missed.id: Leitner.Standing(box: 1, reviewed: Self.monday - 86_400)]

        // Act
        let read = unread.cardsRead(as: .read(standings), beside: Self.gMajor, now: Self.monday)

        // Assert: the missed card first, as due
        #expect(read.face == .question(missed))
        #expect(read.dealt == standings)
    }

    @Test func cardsReadAgainLeaveACardShowingAsItIs() throws {
        // Arrange
        let deal = try CardDeal.deal(
            .intervals, beside: Self.gMajor, standings: .read([:]), on: Self.monday,
            hearing: Self.onA
        ).turned()

        // Act
        let read = deal.cardsRead(as: .read([:]), beside: Self.gMajor, now: Self.monday)

        // Assert
        #expect(read == deal)
    }
}
