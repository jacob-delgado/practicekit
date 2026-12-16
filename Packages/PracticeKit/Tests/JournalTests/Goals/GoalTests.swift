import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// A goal: the days it is on Today, its number, and the one item whose
/// reps count toward it.
@MainActor
struct GoalTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    @Test(arguments: [
        PracticeItem.song(songA), .section(id: "verse-id"), .scale(id: "a-minor-1"),
        .change(id: "g-d"),
    ])
    func aGoalKeepsItsNumberAndTheItemItIsFor(item: PracticeItem) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.addGoal(
            "5 clean in a row", kind: .streak, target: 5, item: item, source: .person, for: sam,
            on: Self.monday, calendar: Self.calendar)

        // Assert
        let goal = try #require(
            try journal.goals(for: sam, on: Self.monday, calendar: Self.calendar).first)
        #expect(goal.item == item)
        #expect(goal.target == 5)
    }

    @Test func aGoalInWordsHasNoNumberAndNoItem() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.addGoal(
            "Relax the shoulders", kind: .text, source: .person, for: sam, on: Self.monday,
            calendar: Self.calendar)

        // Assert
        let goal = try #require(
            try journal.goals(for: sam, on: Self.monday, calendar: Self.calendar).first)
        #expect(goal.target == nil)
        #expect(goal.item == nil)
    }

    @Test func aGoalIsOnTheDayItWasAddedOnAlone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let goal = try journal.addGoal(
            "Verse", kind: .text, source: .person, for: sam, on: Self.monday + 100,
            calendar: Self.calendar)

        // Assert
        #expect(goal.day == DayNumber(Self.monday, in: Self.calendar))
        #expect(goal.dueBy == nil)
        let shown = try [-1.0, 0, 1].map {
            try journal.goals(for: sam, on: Self.monday + $0 * Self.day, calendar: Self.calendar)
                .count
        }
        #expect(shown == [0, 1, 0])
    }

    @Test func aTeachersGoalRunsEveryDayUntilItsDueDay() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let wednesday = Self.monday + 2 * Self.day

        // Act
        let goal = try journal.addGoal(
            "Verse by heart", kind: .text, source: .teacher, for: sam, on: Self.monday,
            by: wednesday, calendar: Self.calendar)

        // Assert: from Monday to Wednesday, both included
        #expect(goal.dueBy == DayNumber(wednesday, in: Self.calendar))
        let shown = try (-1...3).map {
            try journal.goals(
                for: sam, on: Self.monday + Double($0) * Self.day, calendar: Self.calendar
            ).count
        }
        #expect(shown == [0, 1, 1, 1, 0])
    }

    @Test func aDueDayNoLaterThanItsDayLeavesOneDay() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: due the day before it was taken in
        let goal = try journal.addGoal(
            "Verse by heart", kind: .text, source: .teacher, for: sam, on: Self.monday,
            by: Self.monday - Self.day, calendar: Self.calendar)

        // Assert
        #expect(goal.dueBy == nil)
        #expect(
            try journal.goals(for: sam, on: Self.monday, calendar: Self.calendar).map(\.id)
                == [goal.id])
    }

    @Test func goalsBelongToTheirDayAndPerson() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.addGoal(
            "Verse at 80 BPM", kind: .tempo, target: 80, source: .teacher, for: sam,
            on: Self.monday + 100, calendar: Self.calendar)
        try journal.addGoal(
            "Chorus", kind: .text, source: .person, for: sam, on: Self.monday + 90_000,
            calendar: Self.calendar)
        try journal.addGoal(
            "Scales", kind: .text, source: .person, for: alex, on: Self.monday,
            calendar: Self.calendar)

        // Act
        let today = try journal.goals(for: sam, on: Self.monday + 5_000, calendar: Self.calendar)

        // Assert
        #expect(today.map(\.text) == ["Verse at 80 BPM"])
        #expect(today.first?.source == .teacher)
    }

    @Test func goalsAreCheckedOffAndRemoved() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let keep = try journal.addGoal(
            "Verse", kind: .text, source: .person, for: sam, on: Self.monday,
            calendar: Self.calendar)
        let drop = try journal.addGoal(
            "Solo", kind: .text, source: .person, for: sam, on: Self.monday, calendar: Self.calendar
        )

        // Act
        try journal.setDone(keep, true)
        try journal.remove(drop)

        // Assert
        let left = try journal.goals(for: sam, on: Self.monday, calendar: Self.calendar)
        #expect(left.map(\.text) == ["Verse"])
        #expect(left.first?.isDone == true)
    }

    @Test func removingAPersonRemovesTheirGoalsAlone() async throws {
        // Arrange: a goal on a song each, and Sam's teacher's in words
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            try journal.addGoal(
                "5 clean in a row", kind: .streak, target: 5, item: .song(songA),
                source: .person, for: person, on: Self.monday, calendar: Self.calendar)
        }
        try journal.addGoal(
            "Verse by heart", kind: .text, source: .teacher, for: sam, on: Self.monday,
            by: Self.monday + 7 * Self.day, calendar: Self.calendar)

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex's alone is left
        #expect(try journal.rowCounts()["Goal"] == 1)
        #expect(
            try journal.goals(for: alex, on: Self.monday, calendar: Self.calendar).map(\.item)
                == [.song(songA)])
    }
}
