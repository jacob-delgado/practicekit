import Foundation
import SwiftData

/// A person's place with one flash card: its Leitner box and the last
/// review, right or wrong.
@Model
public final class CardReview {
    /// The identity.
    public var id = UUID()
    /// Whose card: a ``Person/id``.
    public var personID = UUID()
    /// The card, by its generated ID.
    public var cardID = ""
    /// The Leitner box it is in now, 1 to 3.
    public var box = 1
    /// When it was last reviewed.
    public var reviewedAt = Date.now
    /// Whether that review was right.
    public var wasRight = false
    /// Reviews in all, and right the first time asked.
    public var reviews = 0

    /// `cardID` for `personID`, reviewed once.
    public init(personID: UUID, cardID: String, box: Int, at date: Date, wasRight: Bool) {
        self.personID = personID
        self.cardID = cardID
        self.box = box
        reviewedAt = date
        self.wasRight = wasRight
        reviews = 1
    }
}

/// Version 6 adds ``CardReview``.
public enum JournalSchemaV6: VersionedSchema {
    /// 6.0.0.
    public static let versionIdentifier = Schema.Version(6, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV5.models + [CardReview.self]
    }
}

extension Journal {
    /// `person`'s reviewed cards, by card ID.
    public func cardReviews(for person: Person) throws -> [String: CardReview] {
        let id = person.id
        let all = try context.fetch(
            FetchDescriptor<CardReview>(predicate: #Predicate { $0.personID == id }))
        return Dictionary(all.map { ($0.cardID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Records a review of `cardID`: right or wrong, and the box it moves
    /// to. The answer is kept too.
    public func review(
        card cardID: String, wasRight: Bool, box: Int, for person: Person, at date: Date
    ) throws {
        try write {
            context.insert(
                CardAnswer(personID: person.id, cardID: cardID, at: date, wasRight: wasRight))
            if let existing = try cardReviews(for: person)[cardID] {
                existing.box = box
                existing.reviewedAt = date
                existing.wasRight = wasRight
                existing.reviews += 1
            } else {
                context.insert(
                    CardReview(
                        personID: person.id, cardID: cardID, box: box, at: date, wasRight: wasRight)
                )
            }
        }
    }

    /// Removes `person`'s card reviews and answers, with the person.
    func removeCardReviews(of person: Person) throws {
        let id = person.id
        try context.delete(model: CardReview.self, where: #Predicate { $0.personID == id })
        try context.delete(model: CardAnswer.self, where: #Predicate { $0.personID == id })
    }
}

/// One answer to a flash card, kept so Progress can tell whether cards
/// come right the first time more often (docs/design.md, *Progress*).
/// ``CardReview`` keeps only where each card is now.
@Model
public final class CardAnswer {
    /// Identity.
    public var id = UUID()
    /// Who answered: a ``Person/id``.
    public var personID = UUID()
    /// The card.
    public var cardID = ""
    /// When.
    public var answeredAt = Date.now
    /// Whether it was right.
    public var wasRight = false

    /// `person`'s answer to `cardID` at `date`.
    public init(personID: UUID, cardID: String, at date: Date, wasRight: Bool) {
        self.personID = personID
        self.cardID = cardID
        answeredAt = date
        self.wasRight = wasRight
    }
}

/// Version 16 adds ``CardAnswer``.
public enum JournalSchemaV16: VersionedSchema {
    /// 16.0.0.
    public static let versionIdentifier = Schema.Version(16, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV15.models + [CardAnswer.self]
    }
}

/// Version 17 adds ``GatePartPass``.
public enum JournalSchemaV17: VersionedSchema {
    /// 17.0.0.
    public static let versionIdentifier = Schema.Version(17, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV16.models + [GatePartPass.self]
    }
}

extension Journal {
    /// `person`'s flash card answers in `interval`, in the order given.
    public func cardAnswers(for person: Person, in interval: DateInterval) throws -> [CardAnswer] {
        let id = person.id
        let start = interval.start
        let end = interval.end
        return try context.fetch(
            FetchDescriptor<CardAnswer>(
                predicate: #Predicate {
                    $0.personID == id && $0.answeredAt >= start && $0.answeredAt < end
                },
                sortBy: [SortDescriptor(\.answeredAt)]))
    }
}
