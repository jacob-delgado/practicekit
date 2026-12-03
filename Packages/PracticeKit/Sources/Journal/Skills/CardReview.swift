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

    /// Records a review of `cardID`: right or wrong, and the box it moves to.
    public func review(
        card cardID: String, wasRight: Bool, box: Int, for person: Person, at date: Date
    ) throws {
        if let existing = try cardReviews(for: person)[cardID] {
            existing.box = box
            existing.reviewedAt = date
            existing.wasRight = wasRight
            existing.reviews += 1
        } else {
            context.insert(
                CardReview(
                    personID: person.id, cardID: cardID, box: box, at: date, wasRight: wasRight))
        }
        try context.save()
    }

    /// Removes `person`'s card reviews, with the person.
    func removeCardReviews(of person: Person) throws {
        let id = person.id
        try context.delete(model: CardReview.self, where: #Predicate { $0.personID == id })
    }
}
