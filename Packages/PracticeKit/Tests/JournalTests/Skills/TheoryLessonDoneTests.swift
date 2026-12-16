import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct TheoryLessonDoneTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aLessonMarkedDoneIsDoneForThatPersonAlone() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.markTheoryLessonDone("keys.notes", for: sam, at: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        let context = journal.container.mainContext
        #expect(try context.fetchCount(FetchDescriptor<TheoryLessonDone>()) == 0)
    }

}
