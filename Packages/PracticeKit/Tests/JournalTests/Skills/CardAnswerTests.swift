import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct CardAnswerTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day = DateInterval(start: noon - 43_200, duration: 86_400)

    @Test func everyAnswerIsKeptInOrder() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: G missed, then right; D right
        try journal.review(card: "circle-G", wasRight: false, box: 1, for: sam, at: Self.noon)
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon + 60)
        try journal.review(card: "circle-D", wasRight: true, box: 2, for: sam, at: Self.noon + 120)

        // Assert
        let answers = try journal.cardAnswers(for: sam, in: Self.day)
        #expect(answers.map(\.cardID) == ["circle-G", "circle-G", "circle-D"])
        #expect(answers.map(\.wasRight) == [false, true, true])
        #expect(answers.map(\.answeredAt) == [Self.noon, Self.noon + 60, Self.noon + 120])
    }

    @Test func onlyTheIntervalsAnswersAreRead() throws {
        // Arrange: one answer today, one the day after
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon)
        try journal.review(
            card: "circle-G", wasRight: true, box: 3, for: sam, at: Self.noon + 86_400)

        // Act
        let answers = try journal.cardAnswers(for: sam, in: Self.day)

        // Assert
        #expect(answers.map(\.answeredAt) == [Self.noon])
    }

    @Test func answersGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<CardAnswer>()) == 0)
    }

    @Test func answersAreBackedUpAndRestored() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.review(card: "circle-G", wasRight: false, box: 1, for: sam, at: Self.noon)

        // Act
        let restored = try Journal(url: nil)
        _ = try restored.restore(try journal.archive())

        // Assert
        let person = try #require(try restored.people().first { $0.name == "Sam" })
        let answers = try restored.cardAnswers(for: person, in: Self.day)
        #expect(answers.map(\.cardID) == ["circle-G"] && answers.map(\.wasRight) == [false])
    }

    @Test func aVersionFifteenJournalOpensAndKeepsAnswers() throws {
        // Arrange: a store written by version 15
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionSixteen-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV15.self)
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
        #expect(try journal.cardAnswers(for: sam, in: Self.day).count == 1)
    }
}
