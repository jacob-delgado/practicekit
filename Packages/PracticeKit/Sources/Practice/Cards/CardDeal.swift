import Foundation
import Theory

/// The flash card on the table: the deck dealt, where in it, and whether
/// the card's question or its answer shows. The card shown is held, not
/// worked out again at each look, so the answer showing is always to the
/// question asked, and I Knew It grades that card.
public struct CardDeal: Equatable, Sendable {
    /// What the card's place shows.
    public enum Face: Equatable, Sendable {
        /// The person's cards couldn't be read: no card is asked until
        /// they are, as no answer could move it between boxes, and an
        /// empty deck would say nothing is due.
        case unread
        /// The deck holds no card now.
        case empty
        /// The card's question, to answer.
        case question(Card)
        /// The card's answer, to say whether it was known.
        case answer(Card)

        /// The card showing, question or answer.
        public var card: Card? {
            switch self {
            case .unread, .empty: nil
            case .question(let card), .answer(let card): card
            }
        }
    }

    /// A change the face showing has no use for.
    public enum Refusal: Error, Equatable, Sendable {
        /// Show Answer with no question showing.
        case noQuestion
        /// I Knew It or Not Yet with no answer showing.
        case noAnswer
    }

    /// The deck dealt.
    public let deck: CardDeck
    /// The day it was dealt, whose order it keeps while open.
    public let day: Date
    /// Where each card stood as it was dealt: an order by what is due keeps
    /// it while open, so answering a card doesn't move the rest under the
    /// next position. Cards dealt before they could be read take the order
    /// they have once read.
    private var dealtAs: Leitner.Standings
    /// Where each card stood as it was dealt, as far as known.
    public var dealt: [String: Leitner.Standing] { dealtAs.known }
    /// Where in the deck's cards the one showing is.
    public private(set) var position: Int
    /// How a Which Mode card showing is heard: drawn for each card, and the
    /// same until it is answered, so Play the Sound repeats it.
    public private(set) var hearing: ModeHearing
    /// What shows.
    public private(set) var face: Face

    /// `deck` dealt beside `page` on `day`, the person's cards standing as
    /// `standings`, its first card's question showing, heard as `hearing`.
    public static func deal(
        _ deck: CardDeck, beside page: TheoryPage, standings: Leitner.Standings, on day: Date,
        hearing: ModeHearing
    ) -> CardDeal {
        var deal = CardDeal(
            deck: deck, day: day, dealtAs: standings, position: 0, hearing: hearing, face: .empty)
        deal.face = deal.question(beside: page, standings: standings, now: day)
        return deal
    }

    /// Show Answer: the answer to the question showing.
    public func turned() throws(Refusal) -> CardDeal {
        guard case .question(let card) = face else { throw .noQuestion }
        var next = self
        next.face = .answer(card)
        return next
    }

    /// I Knew It or Not Yet, said of the answer showing: the next card's
    /// question beside `page`, the person's cards standing as `standings`
    /// at `now`, heard as `hearing`. A deck whose answered cards leave it
    /// keeps its position, which is then the next card.
    public func answered(
        beside page: TheoryPage, standings: Leitner.Standings, now: Date, hearing: ModeHearing
    ) throws(Refusal) -> CardDeal {
        guard case .answer = face else { throw .noAnswer }
        var next = self
        if !deck.answeredCardsLeave { next.position += 1 }
        next.hearing = hearing
        next.face = next.question(beside: page, standings: standings, now: now)
        return next
    }

    /// The page turned to `page`: A Fifth Up asks about it, so it starts
    /// again on its first card's question; any other deck stays as it is.
    public func turningThePage(
        to page: TheoryPage, standings: Leitner.Standings, now: Date
    ) -> CardDeal {
        guard deck.followsThePage else { return self }
        var next = self
        next.position = 0
        next.face = next.question(beside: page, standings: standings, now: now)
        return next
    }

    /// The person's cards read again, as `standings`: what couldn't be
    /// asked while they were unread is, at its place; a card showing stays.
    public func read(
        _ standings: Leitner.Standings, beside page: TheoryPage, now: Date
    )
        -> CardDeal
    {
        guard face == .unread else { return self }
        var next = self
        if case .unread = dealtAs { next.dealtAs = standings }
        next.face = next.question(beside: page, standings: standings, now: now)
        return next
    }

    /// The question at the deal's position, beside `page`.
    private func question(
        beside page: TheoryPage, standings: Leitner.Standings, now: Date
    ) -> Face {
        guard case .read(let standings) = standings else { return .unread }
        let cards = deck.cards(
            beside: page, dealtOn: day, dealt: dealt, standings: standings, now: now)
        guard !cards.isEmpty else { return .empty }
        return .question(Cards.heard(cards[position % cards.count], as: hearing))
    }
}
