import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Quiz
import SwiftData
import Testing

/// Each quiz day's standings at its end, kept as the day ends: every
/// topic's standing equals the quiz's own rating of every answer so far
/// (``QuizRating/standings(from:)``), however the days end, and an answer
/// kept after its day ended moves every day after it. A Debug build
/// fails a write that left them behind.
@MainActor
struct QuizStandingsTests {
    /// Noon, UTC, on the first quiz day of these tests.
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let dayLength: TimeInterval = 86_400

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Every day a test reads.
    private static var days: ClosedRange<DayNumber> {
        let (first, last) = (noon - 10 * dayLength, noon + 30 * dayLength)
        return DayNumber(first, in: calendar)...DayNumber(last, in: calendar)
    }

    /// The topics an answer is kept with: the quiz's five, and one no
    /// build names.
    private static let topics = QuizTopic.allCases.map(\.rawValue) + ["harmonica"]

    /// An answer at `order` to a question of `topic` at `rank`.
    private static func answer(
        _ order: Int, topic: String = QuizTopic.chords.rawValue, rank: Int = 2,
        outcome: QuizOutcome = .right
    ) -> QuizDay.Answer {
        QuizDay.Answer(
            order: order, questionID: "\(topic).\(rank).\(order)", topic: topic, rank: rank,
            outcome: outcome, choice: outcome == .unanswered ? "" : "C", seconds: 5)
    }

    /// `person`'s quiz on the day `days` after the first, its `answers`
    /// kept, left under way.
    private static func quiz(
        _ answers: [QuizDay.Answer], for person: Person, daysAfter days: Int,
        in journal: Journal
    ) throws -> QuizDay {
        let quiz = try #require(
            try journal.startQuiz(
                for: person, at: noon + Double(days) * dayLength, calendar: calendar))
        for answer in answers { try journal.record(answer, in: quiz) }
        return quiz
    }

    /// `person`'s answers on `endedDays` as the quiz reads them: those of
    /// a topic and a rank it names.
    private static func records(
        _ person: Person, on endedDays: [DayNumber], in journal: Journal
    ) throws -> [QuizAnswerRecord] {
        let interval = DateInterval(
            start: days.lowerBound.start(in: calendar), end: days.upperBound.start(in: calendar))
        let answers = try journal.quizAnswers(for: person, in: interval, calendar: calendar)
            .filter { endedDays.contains($0.day) }
        return answers.compactMap { kept -> QuizAnswerRecord? in
            let answer = kept.answer
            guard let topic = QuizTopic(rawValue: answer.topic),
                let rank = QuizRank(rawValue: answer.rank)
            else { return nil }
            return QuizAnswerRecord(
                day: kept.day.start(in: calendar), order: answer.order,
                questionID: answer.questionID, topic: topic, rank: rank, outcome: answer.outcome,
                seconds: answer.seconds)
        }
    }

    /// `person`'s standings at the end of each of `endedDays`, as the
    /// quiz rates their answers so far: every answer of an ended day by
    /// then, as the quiz reads them.
    private static func ratedByTheQuiz(
        _ person: Person, on endedDays: [DayNumber], in journal: Journal
    ) throws -> [DayNumber: [QuizTopic: QuizStanding]] {
        let records = try records(person, on: endedDays, in: journal)
        return Dictionary(
            uniqueKeysWithValues: endedDays.map { day in
                let start = day.start(in: calendar)
                return (day, QuizRating.standings(from: records.filter { $0.day <= start }))
            })
    }

    /// How many answers the quiz reads on each of `endedDays`, and its
    /// score, as the quiz sums them up: none on a day it reads none of.
    private static func scoredByTheQuiz(
        _ person: Person, on endedDays: [DayNumber], in journal: Journal
    ) throws -> [DayNumber: Counted] {
        let records = try records(person, on: endedDays, in: journal)
        let scores = Dictionary(
            uniqueKeysWithValues: QuizScoring.days(from: records).map {
                (DayNumber($0.day, in: calendar), $0.score)
            })
        return Dictionary(
            uniqueKeysWithValues: endedDays.map { day in
                let start = day.start(in: calendar)
                return (
                    day,
                    Counted(
                        named: records.count { $0.day == start }, right: scores[day] ?? 0)
                )
            })
    }

    /// A day's answers the quiz reads, and its right ones.
    struct Counted: Equatable {
        let named: Int
        let right: Int
    }

    /// `person`'s standings at the end of each ended day, as kept.
    private static func kept(
        _ person: Person, in journal: Journal
    ) throws -> [DayNumber: [QuizTopic: QuizStanding]] {
        try journal.quizStandings(of: person, days: days).mapValues(\.standings)
    }

    @Test(arguments: 0..<UInt64(12))
    func eachDaysStandingsAreTheQuizRatingOfTheAnswersSoFar(seed: UInt64) throws {
        // Arrange
        var generator = SeededGenerator(seed: seed)
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var answerCounts: [DayNumber: Int] = [:]

        // Act: days in a random order, each ended as it was taken, or at
        // the next launch
        for day in (0..<6).shuffled(using: &generator) {
            let answers = (0..<Int.random(in: 0...12, using: &generator)).map { order in
                Self.answer(
                    order, topic: Self.topics.randomElement(using: &generator) ?? "",
                    rank: Int.random(in: 0...6, using: &generator),
                    outcome: QuizOutcome.allCases.randomElement(using: &generator) ?? .right)
            }
            let quiz = try Self.quiz(answers, for: sam, daysAfter: day, in: journal)
            if Bool.random(using: &generator) {
                try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
            }
            answerCounts[quiz.day] = answers.count
        }
        try journal.endUnfinishedQuizzes(
            for: sam, before: Self.noon + 30 * Self.dayLength, calendar: Self.calendar)

        // Assert
        #expect(
            try Self.kept(sam, in: journal)
                == Self.ratedByTheQuiz(sam, on: Array(answerCounts.keys), in: journal))
        let facts = try journal.quizStandings(of: sam, days: Self.days)
        #expect(facts.mapValues(\.answerCount) == answerCounts)
        #expect(
            try facts.mapValues { Counted(named: $0.namedAnswerCount, right: $0.rightAnswerCount) }
                == Self.scoredByTheQuiz(sam, on: Array(answerCounts.keys), in: journal))
    }

    @Test func aDayUnderWayKeepsNoStandings() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        _ = try Self.quiz([Self.answer(0)], for: sam, daysAfter: 0, in: journal)

        // Assert
        #expect(try journal.quizStandings(of: sam, days: Self.days).isEmpty)
    }

    /// A read of the standings runs in a context of its own, which holds
    /// only what is saved: read into the writing context, a long range's
    /// rows would stay there, and every save after would pay for each.
    @Test func aStandingsReadSeesOnlyWhatIsSaved() throws {
        // Arrange: a read armed to run as the day's end is about to be
        // saved
        let probe = QuizRecallTests.ReadBeforeSaving()
        let journal = try Journal.inMemory(beforeSaving: { try probe.run() })
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try Self.quiz([Self.answer(0)], for: sam, daysAfter: 0, in: journal)
        probe.read = { try !journal.quizStandings(of: sam, days: Self.days).isEmpty }

        // Act
        try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)

        // Assert
        #expect(probe.saw == [false])
    }

    @Test func aLateAnswerMovesEveryDayAfterItsOwn() throws {
        // Arrange: three days ended, each a right answer about chords
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var quizzes: [QuizDay] = []
        for day in 0..<3 {
            let quiz = try Self.quiz([Self.answer(0)], for: sam, daysAfter: day, in: journal)
            try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
            quizzes.append(quiz)
        }
        let before = try Self.kept(sam, in: journal)

        // Act: the first day's second answer, a miss, kept after it ended
        try journal.record(Self.answer(1, outcome: .wrong), in: quizzes[0])

        // Assert
        let after = try Self.kept(sam, in: journal)
        #expect(after == (try Self.ratedByTheQuiz(sam, on: quizzes.map(\.day), in: journal)))
        #expect(quizzes.allSatisfy { after[$0.day]?[.chords] != before[$0.day]?[.chords] })
    }

    @Test func aLateAnswerPutsRightTheStandingsItMoves() throws {
        // Arrange: Sam's two days, the first's chords rating changed from
        // another context, which no journal write would do
        let folder = try TemporaryFolder()
        let (samID, days): (UUID, [DayNumber])
        do {
            let journal = try Journal(storage: .folder(folder.journal))
            let sam = try journal.addPerson(named: "Sam", role: .student)
            samID = sam.id
            let first = try Self.quiz([Self.answer(0)], for: sam, daysAfter: 0, in: journal)
            try journal.endQuiz(first, early: false, at: first.startedAt + 600)
            let second = try Self.quiz([Self.answer(0)], for: sam, daysAfter: 1, in: journal)
            try journal.endQuiz(second, early: false, at: second.startedAt + 600)
            days = [first.day, second.day]
        }
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let chords = try #require(
            try other.fetch(FetchDescriptor<QuizDayStanding>()).first {
                $0.topic == .chords && $0.quizDay.day == days.first
            })
        chords.setValue(forKey: \.rating, to: 1_234)
        try other.save()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try #require(try journal.people().first { $0.id == samID })
        let quiz = try #require(
            try journal.quizDay(for: sam, on: Self.noon, calendar: Self.calendar))

        // Act: an answer kept late on the first day
        try journal.record(Self.answer(1), in: quiz)

        // Assert
        #expect(
            try Self.kept(sam, in: journal)
                == Self.ratedByTheQuiz(sam, on: days, in: journal))
    }

    /// A way to break a day's standings, and the rules that find it.
    enum Break: CaseIterable, Sendable, CustomTestStringConvertible {
        case ratingChanged, bestNoRank, answeredBelowZero, answerCountChanged
        case namedAnswerCountChanged, rightAnswerCountChanged

        var testDescription: String { "\(self)" }

        /// The rules that find it, in the order the check gives them.
        var rules: [String] {
            switch self {
            case .ratingChanged: ["derived QuizDayStanding"]
            // The standing reads a rank no build names as Beginner, as
            // the fold starts every topic, so only the face finds it.
            case .bestNoRank: ["face QuizDayStanding.standing"]
            case .answeredBelowZero: ["face QuizDayStanding.standing", "derived QuizDayStanding"]
            case .answerCountChanged, .namedAnswerCountChanged, .rightAnswerCountChanged:
                ["derived QuizDay"]
            }
        }

        /// Breaks the first day's chords standing in `context`.
        @MainActor
        func apply(in context: ModelContext) throws {
            let chords = try #require(
                try context.fetch(FetchDescriptor<QuizDayStanding>()).first {
                    $0.topic == .chords
                })
            switch self {
            case .ratingChanged: chords.setValue(forKey: \.rating, to: 1_234)
            case .bestNoRank: chords.setValue(forKey: \.best, to: 9)
            case .answeredBelowZero: chords.setValue(forKey: \.answered, to: -1)
            case .answerCountChanged: chords.quizDay.setValue(forKey: \.answerCount, to: 9)
            case .namedAnswerCountChanged:
                chords.quizDay.setValue(forKey: \.namedAnswerCount, to: 9)
            case .rightAnswerCountChanged:
                chords.quizDay.setValue(forKey: \.rightAnswerCount, to: 9)
            }
        }
    }

    @Test(arguments: Break.allCases)
    func brokenStandingsAreFound(_ broken: Break) throws {
        // Arrange: Sam's day, its standings broken
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try Self.quiz([Self.answer(0)], for: sam, daysAfter: 0, in: journal)
        try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        try broken.apply(in: other)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == broken.rules)
    }
}
