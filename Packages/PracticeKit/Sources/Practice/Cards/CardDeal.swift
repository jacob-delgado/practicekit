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
        /// The deck asked through, each of its `count` cards once: it
        /// stops there, a place to stop, rather than start again, until it
        /// is dealt again. Due never gets here, as its answered cards
        /// leave it, so it ends empty.
        case allAsked(count: Int)
        /// The card's question, to answer.
        case question(Card)
        /// The card's answer, to say whether it was known.
        case answer(Card)

        /// The card showing, question or answer.
        public var card: Card? {
            switch self {
            case .unread, .empty, .allAsked: nil
            case .question(let card), .answer(let card): card
            }
        }
    }

    /// Where the card showing stands in its deck: "3 of 12".
    public struct Place: Equatable, Sendable {
        /// Its number, from 1 for the first asked.
        public let number: Int
        /// How many the deck asks this time through, those answered
        /// included: Due's answered cards have left it, and still count.
        public let count: Int

        /// Card `number` of `count`.
        public init(number: Int, count: Int) {
            self.number = number
            self.count = count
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
    /// Where the card showing stands in its deck; nil with none showing.
    public private(set) var place: Place?
    /// How many cards were answered since the deck was dealt, or since A
    /// Fifth Up started again: Due's left it, so its position can't say.
    private var answeredCount = 0
    /// Which time through the deck this is, from 0: Go Again deals each
    /// in another order.
    private var pass = 0
    /// The cards said Not Yet to this time through, which Go Again asks
    /// first.
    private var notYet: [String] = []
    /// The cards the last time through said Not Yet to, asked first.
    private var askedFirst: Set<String> = []

    /// `deck` dealt beside `page` on `day`, the person's cards standing as
    /// `standings`, its first card's question showing, heard as `hearing`.
    public static func deal(
        _ deck: CardDeck, beside page: TheoryPage, standings: Leitner.Standings, on day: Date,
        hearing: ModeHearing
    ) -> CardDeal {
        var deal = CardDeal(
            deck: deck, day: day, dealtAs: standings, position: 0, hearing: hearing, face: .empty)
        deal.ask(beside: page, standings: standings, now: day)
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
        knewIt: Bool, beside page: TheoryPage, standings: Leitner.Standings, now: Date,
        hearing: ModeHearing
    ) throws(Refusal) -> CardDeal {
        guard case .answer(let card) = face else { throw .noAnswer }
        var next = self
        if !knewIt { next.notYet.append(card.id) }
        if !deck.answeredCardsLeave { next.position += 1 }
        next.answeredCount += 1
        next.hearing = hearing
        next.ask(beside: page, standings: standings, now: now)
        return next
    }

    /// Go Again: the deck dealt again beside `page` at `now`, the person's
    /// cards standing as `standings`, in a new order, the cards this pass
    /// said Not Yet to first.
    public func dealtAgain(
        beside page: TheoryPage, standings: Leitner.Standings, now: Date, hearing: ModeHearing
    ) -> CardDeal {
        var next = CardDeal(
            deck: deck, day: now, dealtAs: standings, position: 0, hearing: hearing, face: .empty)
        next.pass = pass + 1
        next.askedFirst = Set(notYet)
        next.ask(beside: page, standings: standings, now: now)
        return next
    }

    /// The page turned to `page`: A Fifth Up asks about it, so it starts
    /// again on its first card's question. Due asks again where what it
    /// held back may now be asked, or the question showing is one the
    /// page now answers; any other deck, or an answer showing, stays as
    /// it is.
    public func turningThePage(
        to page: TheoryPage, standings: Leitner.Standings, now: Date
    ) -> CardDeal {
        guard deck.followsThePage || asksAgain(beside: page) else { return self }
        var next = self
        // Another key's or mode's cards: a first time through them.
        if deck.followsThePage {
            (next.position, next.answeredCount, next.pass) = (0, 0, 0)
            (next.notYet, next.askedFirst) = ([], [])
        }
        next.ask(beside: page, standings: standings, now: now)
        return next
    }

    /// Whether a deck that holds back what the page answers asks again
    /// beside `page`: nothing showing, which the page held back, or a
    /// question the page now answers, which gives way to the next.
    private func asksAgain(beside page: TheoryPage) -> Bool {
        guard deck.holdsBackWhatThePageAnswers else { return false }
        switch face {
        case .empty: return true
        case .question(let card): return page.answers(card)
        case .answer, .unread, .allAsked: return false
        }
    }

    /// The person's cards read again, as `standings` at `now`, as the page
    /// comes back after a session or another page, or once they could be
    /// read: the card asked stays, its question or its answer, while it is
    /// still in the deck, so leaving the page never loses the person's
    /// place; one answered elsewhere gives way to the next, and what
    /// couldn't be asked while they were unread is, at its place. A deal of
    /// an earlier day than `now`'s is dealt again, in `now`'s order.
    public func cardsRead(
        as standings: Leitner.Standings, beside page: TheoryPage, now: Date,
        calendar: Calendar = .current
    ) -> CardDeal {
        guard calendar.isDate(day, inSameDayAs: now) else {
            return .deal(deck, beside: page, standings: standings, on: now, hearing: hearing)
        }
        var next = self
        if case .unread = dealtAs { next.dealtAs = standings }
        switch face {
        case .allAsked: return self
        case .unread, .empty: next.ask(beside: page, standings: standings, now: now)
        case .question(let card), .answer(let card):
            guard case .read = standings else { return self }
            let cards = next.cards(beside: page, standings: standings, now: now)
            if cards.contains(where: { $0.id == card.id }) {
                next.place = next.place(among: cards)
            } else {
                next.ask(beside: page, standings: standings, now: now)
            }
        }
        return next
    }

    /// Shows the question at the deal's position beside `page`, and its
    /// place; past the last card, that all were asked.
    private mutating func ask(
        beside page: TheoryPage, standings: Leitner.Standings, now: Date
    ) {
        place = nil
        guard case .read = standings else {
            face = .unread
            return
        }
        let cards = cards(beside: page, standings: standings, now: now)
        guard !cards.isEmpty else {
            face = .empty
            return
        }
        // A fixed deck of 12 is asked once through and ends, so "3 of 12"
        // means something; looping round would never say it was done.
        guard position < cards.count else {
            face = .allAsked(count: cards.count)
            return
        }
        place = place(among: cards)
        face = .question(Cards.heard(cards[position], as: hearing))
    }

    /// The deck's cards in the order asked beside `page`, the person's
    /// cards standing as `standings` at `now`: none while unread.
    private func cards(
        beside page: TheoryPage, standings: Leitner.Standings, now: Date
    ) -> [Card] {
        guard case .read(let standings) = standings else { return [] }
        let cards = deck.cards(
            beside: page, dealtOn: day, pass: pass, dealt: dealt, standings: standings, now: now)
        return cards.filter { askedFirst.contains($0.id) }
            + cards.filter { !askedFirst.contains($0.id) }
    }

    /// Where the card at the deal's position stands among `cards`, the
    /// deck's left to ask.
    private func place(among cards: [Card]) -> Place {
        let count = deck.answeredCardsLeave ? answeredCount + cards.count : cards.count
        return Place(number: answeredCount + 1, count: count)
    }
}
