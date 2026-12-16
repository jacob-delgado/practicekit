import Foundation
import Journal
import PracticeVocabulary
import SwiftData
import Testing

@MainActor
struct QuizDayTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private static func answer(order: Int, outcome: QuizOutcome = .right) -> QuizDay.Answer {
        QuizDay.Answer(
            order: order, questionID: "fretboard.note.6-3", topic: "fretboard", rank: 1,
            outcome: outcome, choice: "G", seconds: 7)
    }

    @Test func startingTheQuizUsesUpTheDay() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let first = try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar)
        let again = try journal.startQuiz(for: sam, at: Self.noon + 3_600, calendar: Self.calendar)

        // Assert
        #expect(first?.day == DayNumber(Self.noon, in: Self.calendar))
        #expect(again == nil)
        #expect(try journal.quizDay(for: sam, on: Self.noon, calendar: Self.calendar) != nil)
    }

    @Test func eachPersonHasTheirOwnQuizEachDay() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        _ = try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar)

        // Act
        let alexs = try journal.startQuiz(for: alex, at: Self.noon, calendar: Self.calendar)
        let tomorrow = try journal.startQuiz(
            for: sam, at: Self.noon + 86_400, calendar: Self.calendar)

        // Assert
        #expect(alexs != nil && tomorrow != nil)
    }

    @Test func answersAreKeptInTheOrderAsked() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))

        // Act
        try journal.record(Self.answer(order: 1, outcome: .wrong), in: quiz)
        try journal.record(Self.answer(order: 0), in: quiz)
        try journal.endQuiz(quiz, early: false, at: Self.noon + 300)

        // Assert
        let answers = try journal.quizAnswers(
            for: sam,
            in: DateInterval(start: Self.calendar.startOfDay(for: Self.noon), duration: 86_400),
            calendar: Self.calendar)
        #expect(answers.map(\.order) == [0, 1])
        #expect(answers.map(\.outcome) == [.right, .wrong])
        #expect(quiz.state == .ended(at: Self.noon + 300, early: false))
    }

    @Test func answersOfSeveralDaysComeByDayThenInTheOrderAsked() throws {
        // Arrange: today's quiz answered before yesterday's, each out of order
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let yesterday = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))
        let today = try #require(
            try journal.startQuiz(for: sam, at: Self.noon + 86_400, calendar: Self.calendar))
        try journal.record(Self.answer(order: 1, outcome: .wrong), in: today)
        try journal.record(Self.answer(order: 0), in: today)
        try journal.record(Self.answer(order: 1, outcome: .wrong), in: yesterday)
        try journal.record(Self.answer(order: 0), in: yesterday)

        // Act
        let answers = try journal.quizAnswers(
            for: sam,
            in: DateInterval(start: Self.calendar.startOfDay(for: Self.noon), duration: 2 * 86_400),
            calendar: Self.calendar)

        // Assert
        #expect(answers.map(\.quizDay.day) == [yesterday.day, yesterday.day, today.day, today.day])
        #expect(answers.map(\.order) == [0, 1, 0, 1])
    }

    @Test func aQuizLeftUnderWayEndsAtTheNextLaunch() throws {
        // Arrange: started yesterday, the app quit mid-quiz
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))

        // Act
        try journal.endUnfinishedQuizzes(
            for: sam, before: Self.noon + 86_400, calendar: Self.calendar)

        // Assert: ended as it started, early
        #expect(quiz.state == .ended(at: Self.noon, early: true))
    }

    @Test func aQuizStartedTodayIsUnderWay() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))

        // Act
        try journal.endUnfinishedQuizzes(for: sam, before: Self.noon + 60, calendar: Self.calendar)

        // Assert
        #expect(quiz.state == .running)
    }

    @Test func removingAPersonRemovesTheirQuizzesAlone() async throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            let quiz = try #require(
                try journal.startQuiz(for: person, at: Self.noon, calendar: Self.calendar))
            try journal.record(Self.answer(order: 0), in: quiz)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        let context = journal.container.mainContext
        #expect(try context.fetchCount(FetchDescriptor<QuizDay>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<QuizAnswer>()) == 1)
        #expect(try journal.quizDay(for: alex, on: Self.noon, calendar: Self.calendar) != nil)
    }

}
