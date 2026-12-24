import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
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
        let journal = try Journal.inMemory()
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
        let journal = try Journal.inMemory()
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
        let journal = try Journal.uncheckedInMemory()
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
        #expect(answers.map(\.answer.order) == [0, 1])
        #expect(answers.map(\.answer.outcome) == [.right, .wrong])
        #expect(quiz.state == .ended(at: Self.noon + 300, early: false))
    }

    @Test func answersOfSeveralDaysComeByDayThenInTheOrderAsked() throws {
        // Arrange: today's quiz answered before yesterday's, each out of order
        let journal = try Journal.uncheckedInMemory()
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
        #expect(answers.map(\.day) == [yesterday.day, yesterday.day, today.day, today.day])
        #expect(answers.map(\.answer.order) == [0, 1, 0, 1])
    }

    @Test func aQuizLeftUnderWayEndsAtTheNextLaunch() throws {
        // Arrange: started yesterday, the app quit mid-quiz
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))

        // Act
        try journal.endUnfinishedQuizzes(
            for: sam, before: Self.noon + 86_400, calendar: Self.calendar)

        // Assert: ended as it started, early
        #expect(quiz.state == .ended(at: Self.noon, early: true))
    }

    /// A quiz ends once, as a session does: one asked in a window past
    /// midnight, ended by another window as left from the day before,
    /// stays as that ended it when its window ends it too.
    @Test func aQuizEndsOnce() throws {
        // Arrange: started at noon, ended as left from the day before
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))
        try journal.endUnfinishedQuizzes(
            for: sam, before: Self.noon + 86_400, calendar: Self.calendar)

        // Act & Assert
        #expect(throws: Journal.Failure.quizEnded) {
            try journal.endQuiz(quiz, early: false, at: Self.noon + 86_500)
        }

        // Assert: as it first ended
        #expect(quiz.state == .ended(at: Self.noon, early: true))
    }

    @Test func aQuizStartedTodayIsUnderWay() throws {
        // Arrange
        let journal = try Journal.inMemory()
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
        let journal = try Journal.inMemory()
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
        #expect(try journal.rowCounts()["QuizDay"] == 1)
        #expect(try journal.rowCounts()["QuizAnswer"] == 1)
        #expect(try journal.quizDay(for: alex, on: Self.noon, calendar: Self.calendar) != nil)
    }

    @Test func aMonthsAnswersAreEveryAnswerOnItsDays() throws {
        // Arrange: Sam's quizzes on the last day of the month before, the
        // month's first and last days and the next month's first, and
        // Alex's in the month
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let month = try #require(Self.calendar.dateInterval(of: .month, for: Self.noon))
        let days = [
            month.start - 43_200, month.start + 43_200, month.end - 43_200, month.end + 43_200,
        ]
        for (index, day) in days.enumerated() {
            let quiz = try #require(
                try journal.startQuiz(for: sam, at: day, calendar: Self.calendar))
            try journal.record(Self.answer(order: 0), in: quiz)
            try journal.record(
                Self.answer(order: 1, outcome: index.isMultiple(of: 2) ? .right : .wrong), in: quiz)
            try journal.endQuiz(quiz, early: false, at: day + 300)
        }
        let alexs = try #require(
            try journal.startQuiz(for: alex, at: Self.noon, calendar: Self.calendar))
        try journal.record(Self.answer(order: 0), in: alexs)
        let everything = DateInterval(start: .distantPast, end: .distantFuture)
        let every = try journal.quizAnswers(for: sam, in: everything, calendar: Self.calendar)

        // Act
        let monthsAnswers = try journal.quizAnswers(for: sam, in: month, calendar: Self.calendar)

        // Assert: the month's two quiz days, by day then order
        let inMonth = every.filter {
            let day = $0.day.start(in: Self.calendar)
            return month.start <= day && day < month.end
        }
        #expect(monthsAnswers == inMonth)
        #expect(monthsAnswers.map(\.answer.order) == [0, 1, 0, 1])
        #expect(Set(monthsAnswers.map(\.day)).count == 2)
    }
}

extension QuizDayTests {
    /// An answer whose write was rolled back is kept nowhere: not by its
    /// quiz's end, nor beside the answer kept at its place after it.
    @Test func anAnswerWhoseWriteWasRolledBackIsNoAnswer() throws {
        // Arrange: the first answer's save refused
        let store = RefusingStore()
        let journal = try store.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))
        store.refusing {
            try journal.record(Self.answer(order: 0, outcome: .wrong), in: quiz)
        }

        // Act: the quiz's end, then the answer kept at its place, as Try
        // Again keeps one after the end
        try journal.endQuiz(quiz, early: false, at: Self.noon + 300)
        try journal.record(Self.answer(order: 0), in: quiz)

        // Assert
        #expect(quiz.state == .ended(at: Self.noon + 300, early: false))
        let answers = try journal.quizAnswers(
            for: sam,
            in: DateInterval(start: Self.calendar.startOfDay(for: Self.noon), duration: 86_400),
            calendar: Self.calendar)
        #expect(answers.map(\.answer.order) == [0])
        #expect(answers.map(\.answer.outcome) == [.right])
        #expect(try journal.rowCounts()["QuizAnswer"] == 1)
        #expect(try journal.invariantViolations() == [])
    }
}
