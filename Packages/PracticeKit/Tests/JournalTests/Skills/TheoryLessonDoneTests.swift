import Foundation
@_spi(JournalInvariants) import Journal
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
        #expect(try journal.rowCounts()["TheoryLessonDone"] == 1)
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

    @Test func lessonsDoneGoWithThePerson() async throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            try journal.markTheoryLessonDone("keys.notes", for: person, at: Self.noon)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex's alone is left
        #expect(try journal.rowCounts()["TheoryLessonDone"] == 1)
        #expect(try journal.theoryLessonsDone(for: alex) == ["keys.notes"])
    }

}
