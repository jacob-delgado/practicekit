import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct GoalTargetTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aGoalKeepsItsTarget() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.addGoal(
            "20 minutes", kind: .time, target: 20, source: .person, for: sam, on: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<GoalTarget>()) == 0)
    }

    @Test func aDueDayGoesWithItsGoal() throws {
        // Arrange: a teacher's goal from today until next week
        let journal = try Journal(storage: .inMemory)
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

}
