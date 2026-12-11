import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct CardReviewTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aCardKeepsItsBoxAndLastReview() throws {
        // Arrange
        let journal = try Journal(url: nil)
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
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<CardReview>()) == 0)
    }

    @Test func aVersionFiveJournalOpens() throws {
        // Arrange: a store written by version 5
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "CardReviewTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV5.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(Person(name: "Sam", role: .student, color: "blue"))
            try container.mainContext.save()
        }

        // Act
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon)

        // Assert
        #expect(try journal.cardReviews(for: sam).count == 1)
    }
}

@MainActor
struct JournalVersionSevenTests {
    @Test func aVersionSixJournalOpensAndTakesComments() throws {
        // Arrange: a store written by version 6
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionSeven-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV6.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(Person(name: "Sam", role: .student, color: "blue"))
            try container.mainContext.save()
        }

        // Act
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        let added = try journal.receive(
            ReportComment(
                id: UUID(), personID: sam.id, author: "Ms. Lee", text: "Good", receivedAt: .now),
            sentAt: .now)

        // Assert
        #expect(added)
        #expect(try journal.comments(for: sam).count == 1)
    }
}
