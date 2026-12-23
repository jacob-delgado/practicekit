import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Quiz
import SwiftData
import Testing

/// What the quiz planner reads of a person's answers, from the kept
/// latest answer to each question, each topic's misses and the newest
/// days' answers, is what it worked out from every answer
/// (``QuizMemory/init(history:)``), however the days end and whenever an
/// answer comes; and reading it, or every answer, leaves no answer in the
/// writing context.
@MainActor
struct QuizRecallTests {
    /// Noon, UTC, on the first quiz day of these tests.
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let dayLength: TimeInterval = 86_400
    private static let everything = DateInterval(start: .distantPast, end: .distantFuture)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// The topics an answer is kept with: the quiz's five, and one no
    /// build names.
    private static let topics = QuizTopic.allCases.map(\.rawValue) + ["harmonica"]

    /// An answer at `order` to `question`, of `topic` at `rank`.
    private static func answer(
        _ order: Int, to question: String = "chords.2.a", topic: String = QuizTopic.chords.rawValue,
        rank: Int = 2, outcome: QuizOutcome = .right
    ) -> QuizDay.Answer {
        QuizDay.Answer(
            order: order, questionID: question, topic: topic, rank: rank, outcome: outcome,
            choice: outcome == .unanswered ? "" : "C", seconds: 5)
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

    /// What the planner remembers of `person`'s answers as the app reads
    /// it from the journal (App/Sources/Quiz/QuizRecords.swift,
    /// `memory(in:for:)`).
    private static func remembered(_ person: Person, in journal: Journal) throws -> QuizMemory {
        let recall = try journal.quizRecall(of: person)
        return QuizMemory(
            seen: recall.latest.mapValues {
                QuizMemory.Seen(day: $0.day.start(in: calendar), outcome: $0.outcome)
            },
            misses: recall.misses, lastTen: recall.lastTen)
    }

    /// What the shipped planner worked out from every answer `person`
    /// gave, as the app reads them (`QuizRecords.all`).
    private static func workedOut(_ person: Person, in journal: Journal) throws -> QuizMemory {
        let records = try journal.quizAnswers(for: person, in: everything, calendar: calendar)
            .compactMap { kept -> QuizAnswerRecord? in
                let answer = kept.answer
                guard let topic = QuizTopic(rawValue: answer.topic),
                    let rank = QuizRank(rawValue: answer.rank)
                else { return nil }
                return QuizAnswerRecord(
                    day: kept.day.start(in: calendar), order: answer.order,
                    questionID: answer.questionID, topic: topic, rank: rank,
                    outcome: answer.outcome, seconds: answer.seconds)
            }
        return QuizMemory(history: records)
    }

    @Test(arguments: 0..<UInt64(12))
    func thePlannerRemembersWhatItWorkedOutFromEveryAnswer(seed: UInt64) throws {
        // Arrange
        var generator = SeededGenerator(seed: seed)
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var ended: [(quiz: QuizDay, answers: Int)] = []

        // Act: days in a random order, a few questions asked again and
        // again, most days ended as taken, a few left under way, and an
        // answer now and then kept after its day ended
        for day in (0..<14).shuffled(using: &generator) {
            let count = Int.random(in: 0...12, using: &generator)
            let answers = (0..<count).map { order in
                Self.answer(
                    order, to: "q\(Int.random(in: 0..<9, using: &generator))",
                    topic: Self.topics.randomElement(using: &generator) ?? "",
                    rank: Int.random(in: 0...6, using: &generator),
                    outcome: QuizOutcome.allCases.randomElement(using: &generator) ?? .right)
            }
            let quiz = try Self.quiz(answers, for: sam, daysAfter: day, in: journal)
            if Int.random(in: 0..<5, using: &generator) > 0 {
                try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
                ended.append((quiz, count))
            }
            if !ended.isEmpty, Bool.random(using: &generator) {
                let late = Int.random(in: ended.indices, using: &generator)
                try journal.record(
                    Self.answer(
                        ended[late].answers, to: "q\(Int.random(in: 0..<9, using: &generator))",
                        topic: QuizTopic.allCases.randomElement(using: &generator)?.rawValue ?? "",
                        outcome: .wrong),
                    in: ended[late].quiz)
                ended[late].answers += 1
            }
        }

        // Assert
        #expect(try Self.remembered(sam, in: journal) == Self.workedOut(sam, in: journal))
    }

    @Test func aLateAnswerMovesItsQuestionsLatest() throws {
        // Arrange: the question right on the first two days, both ended
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var quizzes: [QuizDay] = []
        for day in 0..<2 {
            let quiz = try Self.quiz([Self.answer(0)], for: sam, daysAfter: day, in: journal)
            try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
            quizzes.append(quiz)
        }

        // Act: the second day's second answer, a miss of the same
        // question, kept after it ended
        try journal.record(Self.answer(1, outcome: .wrong), in: quizzes[1])

        // Assert
        let latest = try journal.quizRecall(of: sam).latest["chords.2.a"]
        #expect(latest == QuizLatestAnswer(day: quizzes[1].day, order: 1, outcome: .wrong))
        #expect(try Self.remembered(sam, in: journal) == Self.workedOut(sam, in: journal))
    }

    @Test func aTopicLeftOnceLongAgoKeepsItsOneOutcome() throws {
        // Arrange: a chords question left on the first day, then more than
        // a page of days of fretboard questions, every day ended
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let days =
            [[Self.answer(0, outcome: .unanswered)]]
            + Array(
                repeating: [
                    Self.answer(0, to: "fretboard.1.a", topic: QuizTopic.fretboard.rawValue)
                ],
                count: 12)
        for (day, answers) in days.enumerated() {
            let quiz = try Self.quiz(answers, for: sam, daysAfter: day, in: journal)
            try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
        }

        // Act
        let recall = try journal.quizRecall(of: sam)

        // Assert
        #expect(recall.lastTen[.chords] == [.unanswered])
        #expect(recall.lastTen[.fretboard] == Array(repeating: .right, count: 10))
        #expect(recall.lastTen[.keysAndScales] == [])
    }

    /// When two answers to one question at one place in a day, which
    /// `record` allows and the order rule flags, were kept: the day ended
    /// after both, between them, or not yet.
    enum Tie: CaseIterable, Sendable, CustomTestStringConvertible {
        case keptAsTaken, keptAfterTheEnd, leftUnderWay

        var testDescription: String { "\(self)" }
    }

    @Test(arguments: Tie.allCases, [QuizOutcome.wrong, .right])
    func twoAnswersAtOnePlaceLeaveOneLatestWhicheverCameFirst(
        _ tie: Tie, first: QuizOutcome
    ) throws {
        // Arrange: a miss and a right answer at the first place, `first`
        // kept first
        let journal = try Journal.uncheckedInMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let second: QuizOutcome = first == .right ? .wrong : .right
        let quiz = try Self.quiz(
            [Self.answer(0, outcome: first)], for: sam, daysAfter: 0, in: journal)

        // Act
        switch tie {
        case .keptAsTaken:
            try journal.record(Self.answer(0, outcome: second), in: quiz)
            try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
        case .keptAfterTheEnd:
            try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
            try journal.record(Self.answer(0, outcome: second), in: quiz)
        case .leftUnderWay:
            try journal.record(Self.answer(0, outcome: second), in: quiz)
        }

        // Assert: taken in the order of their values, the right one first
        let recall = try journal.quizRecall(of: sam)
        #expect(
            recall.latest["chords.2.a"]
                == QuizLatestAnswer(day: quiz.day, order: 0, outcome: .wrong))
        #expect(recall.lastTen[.chords] == [.right, .wrong])
        #expect(recall.misses[.chords] == 1)
    }

    /// A read of the quiz's answers, made while a write keeps another.
    enum QuizRead: CaseIterable, Sendable, CustomTestStringConvertible {
        /// Every answer, as the Quiz screen's open and Progress read them.
        case everyAnswer
        /// What the planner remembers, as Start reads it.
        case recall

        var testDescription: String { "\(self)" }

        /// Whether the read, made on `journal` for `person`, sees an
        /// answer to `question`.
        @MainActor
        func seesAnAnswer(
            to question: String, of person: Person, in journal: Journal
        ) throws
            -> Bool
        {
            switch self {
            case .everyAnswer:
                try journal.quizAnswers(
                    for: person, in: QuizRecallTests.everything, calendar: QuizRecallTests.calendar
                )
                .contains { $0.answer.questionID == question }
            case .recall: try journal.quizRecall(of: person).latest[question] != nil
            }
        }
    }

    /// What a read made just before each save saw, once armed.
    @MainActor
    final class ReadBeforeSaving {
        var read: (() throws -> Bool)?
        var saw: [Bool] = []

        func run() throws {
            guard let read else { return }
            saw.append(try read())
        }
    }

    @Test(arguments: QuizRead.allCases)
    func aQuizReadSeesOnlyWhatIsSaved(_ quizRead: QuizRead) throws {
        // Arrange: a read armed to run as the next answer is about to be
        // saved
        let probe = ReadBeforeSaving()
        let journal = try Journal(storage: .inMemory, beforeSaving: { try probe.run() })
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try Self.quiz([Self.answer(0)], for: sam, daysAfter: 0, in: journal)
        probe.read = { try quizRead.seesAnAnswer(to: "chords.3.b", of: sam, in: journal) }

        // Act
        try journal.record(Self.answer(1, to: "chords.3.b", rank: 3), in: quiz)

        // Assert: the read ran in a context of its own, which holds only
        // what is saved, never the writing context, which every later
        // save pays for each answer read into
        #expect(probe.saw == [false])
    }

    /// A way to break a question's latest answer, or a topic's misses,
    /// and the rules that find it.
    enum Break: CaseIterable, Sendable, CustomTestStringConvertible {
        case outcomeUnnamed, orderChanged, dayChanged, missesBelowZero, missesChanged

        var testDescription: String { "\(self)" }

        /// The rules that find it, in the order the check gives them.
        var rules: [String] {
            switch self {
            case .outcomeUnnamed:
                ["face QuizQuestionSummary.outcome", "derived QuizQuestionSummary"]
            case .orderChanged, .dayChanged: ["derived QuizQuestionSummary"]
            case .missesBelowZero: ["face QuizDayStanding.standing", "derived QuizDayStanding"]
            case .missesChanged: ["derived QuizDayStanding"]
            }
        }

        /// Breaks the question's latest answer, or the chords standing's
        /// misses, in `context`.
        @MainActor
        func apply(in context: ModelContext) throws {
            let latest = try #require(
                try context.fetch(FetchDescriptor<QuizQuestionSummary>()).first)
            let chords = try #require(
                try context.fetch(FetchDescriptor<QuizDayStanding>()).first {
                    $0.topic == .chords
                })
            switch self {
            case .outcomeUnnamed: latest.setValue(forKey: \.outcomeValue, to: "maybe")
            case .orderChanged: latest.setValue(forKey: \.order, to: 7)
            case .dayChanged: latest.setValue(forKey: \.dayValue, to: latest.dayValue - 1)
            case .missesBelowZero: chords.setValue(forKey: \.misses, to: -1)
            case .missesChanged: chords.setValue(forKey: \.misses, to: 5)
            }
        }
    }

    @Test(arguments: Break.allCases)
    func brokenLatestAnswersAndMissesAreFound(_ broken: Break) throws {
        // Arrange: Sam's day of one miss, its rows broken
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let quiz = try Self.quiz(
            [Self.answer(0, outcome: .wrong)], for: sam, daysAfter: 0, in: journal)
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
