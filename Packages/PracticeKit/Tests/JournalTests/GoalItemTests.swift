import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct GoalItemTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aGoalKeepsTheItemItIsFor() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: the verse at 90 BPM, and 20 minutes of anything
        let verse = try journal.addGoal(
            "Verse: clean at 90 BPM", kind: .tempo, target: 90, item: "section:verse-id",
            source: .person, for: sam, on: Self.noon)
        let minutes = try journal.addGoal(
            "20 minutes of practice", kind: .time, target: 20, source: .person, for: sam,
            on: Self.noon)

        // Assert
        #expect(try journal.items(of: [verse, minutes]) == [verse.id: "section:verse-id"])
    }

    @Test func anItemGoesWithItsGoal() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let goal = try journal.addGoal(
            "5 clean in a row", kind: .streak, target: 5, item: "scale:a-minor-1",
            source: .person, for: sam, on: Self.noon)

        // Act
        try journal.remove(goal)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<GoalItem>()) == 0)
    }

    @Test func itemsGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.addGoal(
            "5 clean in a row", kind: .streak, target: 5, item: "scale:a-minor-1",
            source: .person, for: sam, on: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<GoalItem>()) == 0)
    }

    @Test func anItemIsBackedUpAndRestored() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addGoal(
            "G to C: clean at 60 BPM", kind: .tempo, target: 60, item: "change:G-C",
            source: .person, for: sam, on: Self.noon)

        // Act
        let restored = try Journal(url: nil)
        _ = try restored.restore(try journal.archive())

        // Assert
        let person = try #require(try restored.people().first { $0.name == "Sam" })
        let goals = try restored.goals(for: person, on: Self.noon)
        #expect(try restored.items(of: goals).values.sorted() == ["change:G-C"])
    }

    @Test func aVersionFourteenJournalOpensAndTakesItems() throws {
        // Arrange: a store written by version 14
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionFifteen-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV14.self)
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
        let goal = try journal.addGoal(
            "Clean at 80 BPM", kind: .tempo, target: 80, item: "song:Song A", source: .person,
            for: sam, on: Self.noon)

        // Assert
        #expect(try journal.items(of: [goal]) == [goal.id: "song:Song A"])
    }
}
