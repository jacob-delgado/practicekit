import Foundation
import Journal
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

    private static func answer(
        _ person: Person, day: Date, order: Int, outcome: String = "right"
    ) -> QuizAnswer {
        QuizAnswer(
            personID: person.id, day: day, order: order, questionID: "fretboard.note.6-3",
            topic: "fretboard", rank: 1, outcome: outcome, choice: "G", seconds: 7)
    }

    @Test func startingTheQuizUsesUpTheDay() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let first = try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar)
        let again = try journal.startQuiz(for: sam, at: Self.noon + 3_600, calendar: Self.calendar)

        // Assert
        #expect(first != nil)
        #expect(again == nil)
        #expect(try journal.quizDay(for: sam, on: Self.noon, calendar: Self.calendar) != nil)
    }

    @Test func eachPersonHasTheirOwnQuizEachDay() throws {
        // Arrange
        let journal = try Journal(url: nil)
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
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))

        // Act
        try journal.record(Self.answer(sam, day: quiz.day, order: 1, outcome: "wrong"))
        try journal.record(Self.answer(sam, day: quiz.day, order: 0))
        try journal.endQuiz(quiz, early: false, at: Self.noon + 300)

        // Assert
        let answers = try journal.quizAnswers(
            for: sam, in: DateInterval(start: quiz.day, duration: 86_400))
        #expect(answers.map(\.order) == [0, 1])
        #expect(quiz.endedAt == Self.noon + 300)
    }

    @Test func aQuizLeftUnderWayEndsAtTheNextLaunch() throws {
        // Arrange: started yesterday, the app quit mid-quiz
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))

        // Act
        try journal.endUnfinishedQuizzes(
            for: sam, before: Self.noon + 86_400, calendar: Self.calendar)

        // Assert
        #expect(quiz.endedAt != nil)
        #expect(quiz.endedEarly)
    }

    @Test func quizzesGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        let quiz = try #require(
            try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar))
        try journal.record(Self.answer(sam, day: quiz.day, order: 0))

        // Act
        try journal.remove(sam)

        // Assert
        let context = journal.container.mainContext
        #expect(try context.fetchCount(FetchDescriptor<QuizDay>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<QuizAnswer>()) == 0)
    }

    @Test func aVersionNineJournalOpensAndTakesAQuiz() throws {
        // Arrange: a store written by version 9
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "QuizDayTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV9.self)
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
        let quiz = try journal.startQuiz(for: sam, at: Self.noon, calendar: Self.calendar)

        // Assert
        #expect(quiz != nil)
    }
}
