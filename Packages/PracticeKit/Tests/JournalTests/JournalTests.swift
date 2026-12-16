import Foundation
import Journal
import Testing

@MainActor
struct JournalTests {
    @Test func theFirstLaunchAddsOnePerson() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)

        // Act
        let people = try journal.peopleAddingFirst(named: "Jacob")

        // Assert
        #expect(people.map(\.name) == ["Jacob"])
        #expect(people.first?.role == .student)
    }

    @Test func laterLaunchesKeepThePeopleThereAre() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        try journal.addPerson(named: "Sam", role: .student)

        // Act
        let people = try journal.peopleAddingFirst(named: "Jacob")

        // Assert
        #expect(people.map(\.name) == ["Sam"])
    }

    @Test func eachPersonGetsTheNextAvatarColor() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)

        // Act
        let first = try journal.addPerson(named: "Sam", role: .student)
        let second = try journal.addPerson(named: "Alex", role: .student)

        // Assert
        #expect([first.color, second.color] == Array(Person.colors.prefix(2)))
    }

    @Test func aTeacherReadsEveryStudentsJournalAndAStudentOnlyTheirOwn() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        let teacher = try journal.addPerson(named: "Ms. Rivera", role: .teacher)

        // Act
        let teacherReads = try journal.readableJournals(for: teacher).map(\.name)
        let samReads = try journal.readableJournals(for: sam).map(\.name)

        // Assert
        #expect(teacherReads == ["Sam", "Alex", "Ms. Rivera"])
        #expect(samReads == ["Sam"])
    }

    @Test func theLastPersonCannotBeRemoved() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let only = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert
        #expect(throws: Journal.Failure.lastPerson) { try journal.beginRemoving(only) }
    }

}
