import Foundation
import Practice
import Testing
import Theory

/// A deck asked through: it stops at its end, and Go Again deals it again.
struct GoAgainTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let gMajor = TheoryPage.keys(Key(PitchClass(7)))
    private static let onA = ModeHearing(home: PitchClass(9), sound: .scale)
    private static let intervalsCount = Cards.all.filter {
        [.intervalsByEar, .intervalSizes].contains($0.deck)
    }.count

    /// `deck` dealt on Monday beside G major, no card answered before.
    private static func deal(_ deck: CardDeck) -> CardDeal {
        .deal(deck, beside: gMajor, standings: .read([:]), on: monday, hearing: onA)
    }

    @Test(arguments: [CardDeck.fifthUp, .modes, .fretboard, .chordNotes, .intervals])
    func aDeckEndsAfterItsLastCardInsteadOfStartingAgain(_ deck: CardDeck) throws {
        // Arrange
        var deal = Self.deal(deck)
        let count = try #require(deal.place?.count)

        // Act: every card answered once
        for _ in 0..<count {
            deal = try deal.turned().answered(
                knewIt: true, beside: Self.gMajor, standings: .read([:]), now: Self.monday,
                hearing: Self.onA)
        }

        // Assert: no card asked again, and no place to say
        #expect(deal.face == .allAsked(count: count))
        #expect(deal.place == nil)
        #expect(throws: CardDeal.Refusal.noQuestion) { try deal.turned() }
    }

    /// Go Again deals the deck in a new order, so a second pass isn't
    /// answered from where each card sits.
    @Test(arguments: [CardDeck.fifthUp, .modes, .fretboard, .chordNotes, .intervals])
    func goAgainDealsANewOrder(_ deck: CardDeck) throws {
        // Arrange: the deck asked through, each card known
        let first = try Self.askedThrough(Self.deal(deck))

        // Act
        let again = first.end.dealtAgain(
            beside: Self.gMajor, standings: .read([:]), now: Self.monday, hearing: Self.onA)
        let second = try Self.askedThrough(again)

        // Assert: the same cards, another order
        #expect(Set(second.asked) == Set(first.asked))
        #expect(second.asked.count == first.asked.count)
        #expect(second.asked != first.asked)
    }

    /// Go Again asks first the cards this pass said Not Yet to, as those
    /// most need asking again.
    @Test func goAgainAsksTheNotYetCardsFirst() throws {
        // Arrange: the Intervals deck asked through, its 3rd and 7th not yet
        let first = try Self.askedThrough(Self.deal(.intervals), notYetAt: [2, 6])

        // Act
        let again = first.end.dealtAgain(
            beside: Self.gMajor, standings: .read([:]), now: Self.monday, hearing: Self.onA)
        let second = try Self.askedThrough(again)

        // Assert
        #expect(Set(second.asked.prefix(2)) == [first.asked[2], first.asked[6]])
        #expect(again.place == CardDeal.Place(number: 1, count: Self.intervalsCount))
    }

    /// The IDs of the cards `deal` asks as it is answered through, Not Yet
    /// at the positions `notYetAt` and I Knew It at the rest, and the
    /// deal at its end.
    private static func askedThrough(
        _ deal: CardDeal, notYetAt: Set<Int> = []
    ) throws -> (asked: [String], end: CardDeal) {
        var deal = deal
        var asked: [String] = []
        while case .question(let card) = deal.face {
            deal = try deal.turned().answered(
                knewIt: !notYetAt.contains(asked.count), beside: gMajor, standings: .read([:]),
                now: monday, hearing: onA)
            asked.append(card.id)
        }
        return (asked, deal)
    }
}
