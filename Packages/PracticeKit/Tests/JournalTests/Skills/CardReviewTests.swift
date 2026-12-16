import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct CardReviewTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aCardKeepsItsBoxAndLastReview() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: right into box 2, then wrong back to box 1
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon)
        try journal.review(
            card: "circle-G", wasRight: false, box: 1, for: sam, at: Self.noon + 86_400)

        // Assert
        let review = try #require(try journal.cardReviews(for: sam)["circle-G"])
        #expect(review.box == 1 && !review.wasRight && review.reviews == 2)
        #expect(review.reviewedAt == Self.noon + 86_400)
    }

    @Test func reviewsGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<CardReview>()) == 0)
    }

}

@MainActor
struct JournalVersionSevenTests {
}
