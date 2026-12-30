import Foundation
import SwiftData

/// A person's place with one flash card: its Leitner box, set by the
/// schedule's rule at each answer, and every answer to it.
@Model
final class CardReview {
    #Index<CardReview>([\.person, \.cardID])

    /// The identity.
    var id = UUID()
    /// Whose card it is.
    var person: Person
    /// The card, by its generated ID.
    var cardID = ""
    /// The Leitner box it is in now, 1 to 3: the schedule's rule decided
    /// it at the last answer, and replaying a later rule over the answers
    /// could disagree.
    var box = 1
    /// Every answer to it; removed with it.
    @Relationship(deleteRule: .cascade, inverse: \CardAnswer.review)
    var answers: [CardAnswer]? = []

    /// `cardID` for `person`, in `box`.
    init(person: Person, cardID: String, box: Int) {
        self.person = person
        self.cardID = cardID
        self.box = box
    }
}

/// One answer to a flash card, kept so the schedule knows when a card was
/// last answered, and Progress whether cards come right the first time
/// more often (docs/design.md, *Progress*).
@Model
public final class CardAnswer {
    #Index<CardAnswer>([\.review, \.answeredAt])

    /// Identity.
    public internal(set) var id = UUID()
    /// The card answered, as the person stands with it.
    var review: CardReview
    /// When.
    public internal(set) var answeredAt = Date.now
    /// Whether it was right.
    public internal(set) var wasRight = false

    /// An answer to `review`'s card at `date`, right or not.
    init(review: CardReview, at date: Date, wasRight: Bool) {
        self.review = review
        answeredAt = date
        self.wasRight = wasRight
    }

    /// The card, by its generated ID.
    public var cardID: String { review.cardID }
}

extension CardAnswer {
    /// An answer to a flash card as kept, read as values.
    public struct Kept: Equatable, Sendable {
        /// The card, by its generated ID.
        public let cardID: String
        /// When it was answered.
        public let answeredAt: Date
        /// Whether it was right.
        public let wasRight: Bool
    }
}

/// Where a person stands with a card: its box, and its latest answer as
/// far back as asked.
public struct CardStanding: Equatable, Sendable {
    /// Its box, 1 to 3.
    public let box: Int
    /// When it was last answered; nil when not since the day asked.
    public let lastAnsweredAt: Date?

    /// A card in `box`, last answered at `lastAnsweredAt`.
    public init(box: Int, lastAnsweredAt: Date?) {
        self.box = box
        self.lastAnsweredAt = lastAnsweredAt
    }
}

extension Journal {
    /// The box of each card `person` has answered, by card ID.
    public func cardBoxes(for person: Person) throws -> [String: Int] {
        try cardReviews(of: person).reduce(into: [:]) { $0[$1.cardID] = $1.box }
    }

    /// Where `person` stands with each card they have answered, by card
    /// ID: its box, and its latest answer since `start`, which the
    /// schedule sets as far back as a review can still matter. Only those
    /// answers are read.
    public func cardStandings(
        for person: Person, answeredSince start: Date
    ) throws -> [String: CardStanding] {
        let id = person.persistentModelID
        let answers = try context.fetch(
            FetchDescriptor<CardAnswer>(
                predicate: #Predicate {
                    $0.review.person.persistentModelID == id && $0.answeredAt >= start
                }))
        let latest = answers.reduce(into: [String: Date]()) { latest, answer in
            latest[answer.cardID] = max(
                latest[answer.cardID] ?? answer.answeredAt, answer.answeredAt)
        }
        return try cardReviews(of: person).reduce(into: [:]) { standings, review in
            standings[review.cardID] = CardStanding(
                box: review.box, lastAnsweredAt: latest[review.cardID])
        }
    }

    /// How many answers `person` gave to the cards `ids` names, in all.
    public func cardAnswerCount(for person: Person, ofCards ids: Set<String>) throws -> Int {
        let id = person.persistentModelID
        let cards = Array(ids)
        return try context.fetchCount(
            FetchDescriptor<CardAnswer>(
                predicate: #Predicate {
                    $0.review.person.persistentModelID == id && cards.contains($0.review.cardID)
                }))
    }

    /// Records an answer to `cardID`, right or wrong, and the box it
    /// moves to.
    public func review(
        card cardID: String, wasRight: Bool, box: Int, for person: Person, at date: Date
    ) throws {
        try write {
            let review: CardReview
            if let kept = try cardReview(of: cardID, for: person) {
                review = kept
                review.box = box
            } else {
                review = CardReview(person: person, cardID: cardID, box: box)
                context.insert(review)
            }
            context.insert(CardAnswer(review: review, at: date, wasRight: wasRight))
        }
    }

    /// `person`'s flash card answers in `interval`, in the order given,
    /// as values, read in a throwaway context: Progress's All reads every
    /// answer ever, tens of thousands over a decade, which read in the
    /// writing context stayed registered there and slowed each save after.
    public func cardAnswers(
        for person: Person, in interval: DateInterval
    ) throws -> [CardAnswer.Kept] {
        let id = person.persistentModelID
        let (start, end) = (interval.start, interval.end)
        var answers = FetchDescriptor<CardAnswer>(
            predicate: #Predicate {
                $0.review.person.persistentModelID == id && $0.answeredAt >= start
                    && $0.answeredAt < end
            },
            sortBy: [SortDescriptor(\.answeredAt)])
        answers.relationshipKeyPathsForPrefetching = [\.review]
        return try readingContext().fetch(answers).map {
            CardAnswer.Kept(cardID: $0.cardID, answeredAt: $0.answeredAt, wasRight: $0.wasRight)
        }
    }

    /// The cards `person` has answered.
    private func cardReviews(of person: Person) throws -> [CardReview] {
        let id = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<CardReview>(predicate: #Predicate { $0.person.persistentModelID == id })
        )
    }

    /// `person`'s standing with `cardID`, when they have answered it.
    private func cardReview(of cardID: String, for person: Person) throws -> CardReview? {
        let id = person.persistentModelID
        var descriptor = FetchDescriptor<CardReview>(
            predicate: #Predicate { $0.person.persistentModelID == id && $0.cardID == cardID })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
