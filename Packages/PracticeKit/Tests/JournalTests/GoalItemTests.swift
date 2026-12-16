import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct GoalItemTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aGoalKeepsTheItemItIsFor() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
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

}
