import Foundation
import PracticeVocabulary
import SwiftData

/// A day's Daily Quiz: written at Start, which uses up the day, and ended
/// when the last question is answered or the person leaves it. Its
/// answers are its own, removed with it.
@Model
public final class QuizDay {
    #Index<QuizDay>([\.person, \.dayValue])

    /// Where a quiz stands.
    public enum State: Equatable, Sendable {
        /// Under way.
        case running
        /// Ended at a time, early when the person left before the last
        /// question.
        case ended(at: Date, early: Bool)
    }

    /// The identity.
    public internal(set) var id = UUID()
    /// Who took it.
    public internal(set) var person: Person
    /// The day, as a ``DayNumber`` raw value.
    var dayValue: Int
    /// When Start was pressed.
    public internal(set) var startedAt = Date.now
    /// When it ended; nil while it is under way.
    var endedAt: Date?
    /// Whether the person left before the last question.
    var endedEarly = false
    /// Its answers; removed with it.
    @Relationship(deleteRule: .cascade, inverse: \QuizAnswer.quizDay)
    var answers: [QuizAnswer]? = []
    /// Each topic's standing at its end, once ended; removed with it.
    /// Derived (``QuizDayStanding``).
    @Relationship(deleteRule: .cascade, inverse: \QuizDayStanding.quizDay)
    var standings: [QuizDayStanding]? = []
    /// How many of its answers are of a topic and a rank the quiz names,
    /// once ended; none while under way. Derived: only ``apply(_:)`` sets
    /// it.
    public private(set) var namedAnswerCount = 0
    /// How many of those were right, its score, once ended; none while
    /// under way. Derived: only ``apply(_:)`` sets it.
    public private(set) var rightAnswerCount = 0

    /// `person`'s quiz on `day`, started at `date`.
    init(person: Person, day: DayNumber, startedAt date: Date) {
        self.person = person
        dayValue = day.rawValue
        startedAt = date
    }

    /// The day it was taken.
    public var day: DayNumber { DayNumber(kept: dayValue) }

    /// Whether it is under way, or how it ended.
    public var state: State {
        endedAt.map { .ended(at: $0, early: endedEarly) } ?? .running
    }

    /// Keeps the counts of `facts`, the fold's, leaving each column
    /// unchanged when it holds its count already.
    func apply(_ facts: QuizDayFacts) {
        if facts.namedAnswerCount != namedAnswerCount {
            namedAnswerCount = facts.namedAnswerCount
        }
        if facts.rightAnswerCount != rightAnswerCount {
            rightAnswerCount = facts.rightAnswerCount
        }
    }
}

extension QuizDay {
    /// A question of a quiz as kept, read as values: its quiz's day, and
    /// how it was answered or left.
    public struct KeptAnswer: Equatable, Sendable {
        /// The quiz's day.
        public let day: DayNumber
        /// The question as answered or left.
        public let answer: Answer
    }

    /// One question of a quiz as answered or left, to keep.
    public struct Answer: Equatable, Sendable {
        /// Its place in the day's quiz, from 0.
        public let order: Int
        /// The question's id in the bank.
        public let questionID: String
        /// Its topic, as the quiz names it, when asked.
        public let topic: String
        /// Its rank when asked, 1 (Beginner) to 5 (Expert).
        public let rank: Int
        /// How it went.
        public let outcome: QuizOutcome
        /// The choice given; empty when unanswered.
        public let choice: String
        /// Seconds spent on it.
        public let seconds: Double

        /// The question `questionID`, asked at `order`, as it went.
        public init(
            order: Int, questionID: String, topic: String, rank: Int, outcome: QuizOutcome,
            choice: String, seconds: Double
        ) {
            self.order = order
            self.questionID = questionID
            self.topic = topic
            self.rank = rank
            self.outcome = outcome
            self.choice = choice
            self.seconds = seconds
        }
    }
}

/// One question of a day's quiz: which, as the bank asked it then, and how
/// it went. The bank's topics and ranks are tuned between versions, so
/// the question's then are kept.
@Model
public final class QuizAnswer {
    /// The identity.
    public internal(set) var id = UUID()
    /// The quiz it was asked in.
    public internal(set) var quizDay: QuizDay
    /// Its place in the day's quiz, from 0.
    public internal(set) var order = 0
    /// The question's id in the bank.
    public internal(set) var questionID = ""
    /// Its topic, as the quiz named it when asked.
    public internal(set) var topic = ""
    /// Its rank when asked, 1 (Beginner) to 5 (Expert).
    public internal(set) var rank = 1
    /// How it went, as a ``QuizOutcome`` raw value.
    var outcomeValue = QuizOutcome.unanswered.rawValue
    /// The choice given; empty when unanswered.
    public internal(set) var choice = ""
    /// Seconds spent on it.
    public internal(set) var seconds = 0.0

    /// `answer`, asked in `quizDay`.
    init(_ answer: QuizDay.Answer, in quizDay: QuizDay) {
        self.quizDay = quizDay
        order = answer.order
        questionID = answer.questionID
        topic = answer.topic
        rank = answer.rank
        outcomeValue = answer.outcome.rawValue
        choice = answer.choice
        seconds = answer.seconds
    }

    /// How it went.
    public var outcome: QuizOutcome { QuizOutcome(rawValue: outcomeValue) ?? .unanswered }
}

extension Journal {
    /// `person`'s quiz on the day of `date`, if they started one.
    public func quizDay(
        for person: Person, on date: Date, calendar: Calendar = .current
    ) throws -> QuizDay? {
        let id = person.persistentModelID
        let day = DayNumber(date, in: calendar).rawValue
        var descriptor = FetchDescriptor<QuizDay>(
            predicate: #Predicate { $0.person.persistentModelID == id && $0.dayValue == day })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Starts `person`'s quiz for the day of `date`, which uses the day up;
    /// nil when they already took that day's.
    public func startQuiz(
        for person: Person, at date: Date, calendar: Calendar = .current
    ) throws -> QuizDay? {
        try write {
            guard try quizDay(for: person, on: date, calendar: calendar) == nil else { return nil }
            let quiz = QuizDay(person: person, day: DayNumber(date, in: calendar), startedAt: date)
            context.insert(quiz)
            return quiz
        }
    }

    /// Keeps `answer` in `quiz`; one kept after the quiz ended moves the
    /// standings of its day and every ended day after it.
    public func record(_ answer: QuizDay.Answer, in quiz: QuizDay) throws {
        try write {
            context.insert(QuizAnswer(answer, in: quiz))
            if quiz.endedAt != nil { try rederiveQuiz(quiz.person, from: quiz.day) }
        }
    }

    /// Ends `quiz` at `date`, early when the person left it, and keeps the
    /// standings at its end, and at the end of every ended day after it.
    /// A quiz ends once: ended again, as when a window asks it past
    /// midnight while another ends it as left from the day before, it
    /// throws ``Failure/quizEnded`` and stays as it ended.
    public func endQuiz(_ quiz: QuizDay, early: Bool, at date: Date) throws {
        try write {
            guard quiz.endedAt == nil else { throw Failure.quizEnded }
            quiz.endedAt = date
            quiz.endedEarly = early
            try rederiveQuiz(quiz.person, from: quiz.day)
        }
    }

    /// Ends each of `person`'s quizzes from a day before `date`'s that is
    /// still under way, left when the app quit: early, as it started; and
    /// keeps the standings from the first of them on.
    public func endUnfinishedQuizzes(
        for person: Person, before date: Date, calendar: Calendar = .current
    ) throws {
        try write {
            let id = person.persistentModelID
            let today = DayNumber(date, in: calendar).rawValue
            let open = try context.fetch(
                FetchDescriptor<QuizDay>(
                    predicate: #Predicate {
                        $0.person.persistentModelID == id && $0.dayValue < today
                            && $0.endedAt == nil
                    }))
            for quiz in open {
                quiz.endedAt = quiz.startedAt
                quiz.endedEarly = true
            }
            if let first = open.map(\.day).min() { try rederiveQuiz(person, from: first) }
        }
    }

    /// `person`'s quiz answers on the days that begin within `interval`
    /// in `calendar`, by day, then in the order asked: read in a throwaway
    /// context and returned as values, so no answer stays in the writing
    /// context, which every save pays for.
    public func quizAnswers(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [QuizDay.KeptAnswer] {
        let reading = readingContext()
        let id = person.persistentModelID
        let days = DayNumber.rawValues(beginningIn: interval, in: calendar)
        let (first, end) = (days.lowerBound, days.upperBound)
        // The days through their (person, day) index, then their answers
        // by the days' ids: a predicate across the link to the day reads
        // every answer in the household to find a month's.
        let quizDays = try reading.fetchIdentifiers(
            FetchDescriptor<QuizDay>(
                predicate: #Predicate {
                    $0.person.persistentModelID == id && $0.dayValue >= first
                        && $0.dayValue < end
                }))
        var descriptor = FetchDescriptor<QuizAnswer>(
            predicate: #Predicate { quizDays.contains($0.quizDay.persistentModelID) },
            sortBy: [SortDescriptor(\.quizDay.dayValue), SortDescriptor(\.order)])
        // Each answer's day with it: faulted one by one, a decade's days
        // took a third of the read.
        descriptor.relationshipKeyPathsForPrefetching = [\.quizDay]
        return try reading.fetch(descriptor).map { answer in
            QuizDay.KeptAnswer(
                day: answer.quizDay.day,
                answer: QuizDay.Answer(
                    order: answer.order, questionID: answer.questionID, topic: answer.topic,
                    rank: answer.rank, outcome: answer.outcome, choice: answer.choice,
                    seconds: answer.seconds))
        }
    }
}
