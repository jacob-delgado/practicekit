import Foundation
import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

@MainActor
struct SessionTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)  // 2026-12-07 00:00 UTC

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func start(
        _ journal: Journal, _ person: Person, at date: Date
    ) throws -> PracticeSession {
        try journal.startSession(
            for: person, plannedMinutes: 10, song: songA,
            steps: [(.tune, 1), (.song, 9)], at: date)
    }

    @Test func aSessionKeepsItsPlannedStepsInOrder() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let session = try Self.start(journal, sam, at: Self.monday)

        // Assert
        #expect(session.orderedSteps.map(\.kind) == ["tune", "song"])
        #expect(session.orderedSteps.map(\.plannedMinutes) == [1, 9])
    }

    @Test func practicedTimeLeavesOutPauses() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.start(journal, sam, at: Self.monday)

        // Act
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 120)

        // Assert
        #expect(session.practicedSeconds == 480)
    }

    @Test func everyRepIsKeptWithTheColdRunMarked() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try #require(try Self.start(journal, sam, at: Self.monday).orderedSteps.last)

        // Act
        try journal.recordRep(
            clean: false, coldRun: true, tempoBPM: 80, in: step, at: Self.monday + 10)
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: 80, in: step, at: Self.monday + 20)

        // Assert
        #expect(step.orderedReps.map(\.isColdRun) == [true, false])
        #expect(step.orderedReps.map(\.isClean) == [false, true])
    }

    @Test func practiceDaysCountFinishedSessionsOnlyAndOnlyTheirOwner() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let day = 86_400.0
        try journal.finish(
            try Self.start(journal, sam, at: Self.monday + 3_600), at: Self.monday + 3_900,
            pausedSeconds: 0)
        try journal.finish(
            try Self.start(journal, sam, at: Self.monday + 2 * day),
            at: Self.monday + 2 * day + 300, pausedSeconds: 0)
        _ = try Self.start(journal, sam, at: Self.monday + 3 * day)
        try journal.finish(
            try Self.start(journal, alex, at: Self.monday + 4 * day),
            at: Self.monday + 4 * day + 60, pausedSeconds: 0)

        // Act
        let days = try journal.practiceDays(
            for: sam, in: DateInterval(start: Self.monday, duration: 7 * day),
            calendar: Self.calendar)

        // Assert
        #expect(Set(days.keys) == [Self.monday, Self.monday + 2 * day])
    }

    @Test func fiveMinutesMakeAShortPracticeDay() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.finish(
            try Self.start(journal, sam, at: Self.monday + 3_600), at: Self.monday + 3_900,
            pausedSeconds: 0)

        // Act
        let days = try journal.practiceDays(
            for: sam, in: DateInterval(start: Self.monday, duration: 86_400),
            calendar: Self.calendar)

        // Assert
        #expect(days == [Self.monday: .short])
    }

    @Test func aLessonDayIsAFullPracticeDay() throws {
        // Arrange: a lesson on Tuesday with no practice, and one on
        // Wednesday after five minutes of practice
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let day = 86_400.0
        try journal.setLessonDay(true, on: Self.monday + day, for: sam, calendar: Self.calendar)
        try journal.finish(
            try Self.start(journal, sam, at: Self.monday + 2 * day),
            at: Self.monday + 2 * day + 300,
            pausedSeconds: 0)
        try journal.setLessonDay(true, on: Self.monday + 2 * day, for: sam, calendar: Self.calendar)

        // Act
        let days = try journal.practiceDays(
            for: sam, in: DateInterval(start: Self.monday, duration: 7 * day),
            calendar: Self.calendar)

        // Assert
        #expect(days == [Self.monday + day: .full, Self.monday + 2 * day: .full])
    }

    @Test func goalsBelongToTheirDayAndPerson() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.addGoal(
            "Verse at 80 BPM", kind: .tempo, source: .teacher, for: sam, on: Self.monday + 100,
            calendar: Self.calendar)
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

    @Test func removingAPersonRemovesTheirSessionsStepsAndRepsAlone() throws {
        // Arrange: a session each, each with a rep
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            let session = try Self.start(journal, person, at: Self.monday)
            let step = try #require(session.orderedSteps.first)
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: 80, in: step, at: Self.monday + 30)
            try journal.finish(session, at: Self.monday + 60, pausedSeconds: 0)
        }
        let context = journal.container.mainContext
        let stepsEach = try context.fetchCount(FetchDescriptor<SessionStep>()) / 2

        // Act
        try journal.remove(sam)

        // Assert: Alex's alone remain
        #expect(try context.fetchCount(FetchDescriptor<PracticeSession>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<SessionStep>()) == stepsEach)
        #expect(try context.fetchCount(FetchDescriptor<RepRecord>()) == 1)
        #expect(try journal.people().map(\.id) == [alex.id])
    }

    @Test func aStepKeepsItsFirstStartAndLastLeave() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try #require(try Self.start(journal, sam, at: Self.monday).orderedSteps.first)

        // Act: enter, leave, come back, leave again
        try journal.enter(step, at: Self.monday + 10)
        try journal.leave(step, at: Self.monday + 60)
        try journal.enter(step, at: Self.monday + 100)
        try journal.leave(step, at: Self.monday + 150)

        // Assert
        #expect(step.startedAt == Self.monday + 10)
        #expect(step.endedAt == Self.monday + 150)
    }

    @Test func aSessionIsRatedWithAFeelingAndANote() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.start(journal, sam, at: Self.monday)

        // Act
        try journal.rate(session, feeling: .tooEasy, note: "Chorus change is clean now")

        // Assert
        #expect(session.feeling == .tooEasy)
        #expect(session.note == "Chorus change is clean now")
    }

    @Test func goalsAreCheckedOffAndRemoved() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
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
}
