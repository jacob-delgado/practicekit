import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct GoalTargetTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aGoalKeepsItsTarget() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: clean at 90 BPM, and a free-text goal with no target
        let tempo = try journal.addGoal(
            "Clean at 90 BPM", kind: .tempo, target: 90, source: .person, for: sam, on: Self.noon)
        let text = try journal.addGoal(
            "Relax the shoulders", kind: .text, source: .person, for: sam, on: Self.noon)

        // Assert
        let targets = try journal.targets(of: [tempo, text])
        #expect(targets == [tempo.id: 90])
    }

    @Test func aTargetGoesWithItsGoal() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let goal = try journal.addGoal(
            "20 minutes", kind: .time, target: 20, source: .person, for: sam, on: Self.noon)

        // Act
        try journal.remove(goal)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<GoalTarget>()) == 0)
    }

    @Test func targetsGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.addGoal(
            "20 minutes", kind: .time, target: 20, source: .person, for: sam, on: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<GoalTarget>()) == 0)
    }

    @Test func aTargetIsBackedUpAndRestored() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addGoal(
            "10 clean in a row", kind: .streak, target: 10, source: .person, for: sam, on: Self.noon
        )

        // Act
        let restored = try Journal(url: nil)
        _ = try restored.restore(try journal.archive())

        // Assert
        let person = try #require(try restored.people().first { $0.name == "Sam" })
        let goals = try restored.goals(for: person, on: Self.noon)
        #expect(try restored.targets(of: goals).values.sorted() == [10])
    }

    @Test func aVersionEightJournalOpensAndTakesTargets() throws {
        // Arrange: a store written by version 8
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionNine-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV8.self)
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
            "Clean at 80 BPM", kind: .tempo, target: 80, source: .person, for: sam, on: Self.noon)

        // Assert
        #expect(try journal.targets(of: [goal]) == [goal.id: 80])
    }

    @Test func aDueDayGoesWithItsGoal() throws {
        // Arrange: a teacher's goal from today until next week
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let goal = try journal.addGoal(
            "Verse by heart", kind: .text, source: .teacher, for: sam, on: Self.noon,
            by: Self.noon + 7 * 86_400)

        // Act
        try journal.remove(goal)

        // Assert: no longer on any of its days
        #expect(try journal.goals(for: sam, on: Self.noon + 86_400).isEmpty)
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<GoalDueDay>()) == 0)
    }

    @Test func aDueDayIsBackedUpAndRestored() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let goal = try journal.addGoal(
            "Verse by heart", kind: .text, source: .teacher, for: sam, on: Self.noon,
            by: Self.noon + 7 * 86_400)
        let days = try journal.days(of: [goal])

        // Act
        let restored = try Journal(url: nil)
        try restored.restore(
            JSONDecoder().decode(
                JournalArchive.self, from: JSONEncoder().encode(journal.archive())))

        // Assert
        let person = try #require(try restored.people().first)
        let back = try restored.goals(for: person, on: Self.noon + 3 * 86_400)
        #expect(back.map(\.text) == ["Verse by heart"])
        #expect(try restored.days(of: back)[goal.id] == days[goal.id])
    }

    @Test func aVersion26JournalOpensAndTakesADueDay() throws {
        // Arrange: a store written by version 26, with Sam
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionTwentySeven-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV26.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(Person(name: "Sam", role: .student, color: "blue"))
            try container.mainContext.save()
        }

        // Act: opened, and a teacher's goal until next week added
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        try journal.addGoal(
            "Verse by heart", kind: .text, source: .teacher, for: sam, on: Self.noon,
            by: Self.noon + 7 * 86_400)

        // Assert
        #expect(try journal.goals(for: sam, on: Self.noon + 86_400).count == 1)
    }
}
