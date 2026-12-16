import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct TheoryLessonDoneTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aLessonMarkedDoneIsDoneForThatPersonAlone() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act: twice, as a second click would
        try journal.markTheoryLessonDone("keys.notes", for: sam, at: Self.noon)
        try journal.markTheoryLessonDone("keys.notes", for: sam, at: Self.noon + 60)

        // Assert
        #expect(try journal.theoryLessonsDone(for: sam) == ["keys.notes"])
        #expect(try journal.theoryLessonsDone(for: alex).isEmpty)
        let context = journal.container.mainContext
        #expect(try context.fetchCount(FetchDescriptor<TheoryLessonDone>()) == 1)
    }

    @Test func aLessonCanBeMarkedNotDoneAgain() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.markTheoryLessonDone("keys.notes", for: sam, at: Self.noon)
        try journal.markTheoryLessonDone("keys.intervals", for: sam, at: Self.noon)

        // Act
        try journal.markTheoryLessonNotDone("keys.notes", for: sam)

        // Assert
        #expect(try journal.theoryLessonsDone(for: sam) == ["keys.intervals"])
    }

    @Test func lessonsDoneGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.markTheoryLessonDone("keys.notes", for: sam, at: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        let context = journal.container.mainContext
        #expect(try context.fetchCount(FetchDescriptor<TheoryLessonDone>()) == 0)
    }

    @Test func aVersionThirteenJournalOpensWithNoLessonsDone() throws {
        // Arrange: a store written by version 13
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "TheoryLessonDoneTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV13.self)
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

        // Assert
        #expect(try journal.theoryLessonsDone(for: sam).isEmpty)
    }
}
