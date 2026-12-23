import Foundation
import PracticeVocabulary

/// A quiz answer as the standings fold reads it: its stored values
/// copied, and nothing worked out from them. What a topic or a rank the
/// quiz no longer names means, and what counts as answered, is the
/// fold's.
public struct AnswerFacts: Hashable, Sendable {
    /// Its place in the day's quiz.
    public var order: Int
    /// The question's id in the bank.
    public var questionID: String
    /// Its topic, as the quiz named it when asked.
    public var topic: String
    /// Its rank when asked, as kept.
    public var rank: Int
    /// How it went, as a ``QuizOutcome`` raw value.
    public var outcome: String

    /// The answer at `order` to `questionID`, of `topic` at `rank`, as
    /// `outcome` says it went.
    public init(order: Int, questionID: String, topic: String, rank: Int, outcome: String) {
        self.order = order
        self.questionID = questionID
        self.topic = topic
        self.rank = rank
        self.outcome = outcome
    }
}

/// A quiz day as its end leaves it: each topic's standing and misses so
/// far, how many answers the day holds, and how many of them the quiz
/// scores and were right.
public struct QuizDayFacts: Equatable, Sendable {
    /// Each topic's standing after the day's answers.
    public var standings: [QuizTopic: QuizStanding]
    /// Each topic's answers that weren't right, so far: wrong or left.
    public var misses: [QuizTopic: Int]
    /// The day's answers, every one kept.
    public var answerCount: Int
    /// The day's answers of a topic and a rank the quiz names, which its
    /// scores and streak read; right, wrong or left.
    public var namedAnswerCount: Int
    /// Those of them that were right: the day's score.
    public var rightAnswerCount: Int

    /// `standings` and `misses`, after `answerCount` answers,
    /// `namedAnswerCount` of them named and `rightAnswerCount` right.
    public init(
        standings: [QuizTopic: QuizStanding], misses: [QuizTopic: Int], answerCount: Int,
        namedAnswerCount: Int, rightAnswerCount: Int
    ) {
        self.standings = standings
        self.misses = misses
        self.answerCount = answerCount
        self.namedAnswerCount = namedAnswerCount
        self.rightAnswerCount = rightAnswerCount
    }
}

/// A question's latest answer: its quiz's day, its place in that day's
/// quiz, and how it went.
public struct QuizLatestAnswer: Equatable, Sendable {
    /// The quiz's day.
    public let day: DayNumber
    /// Its place in the day's quiz.
    public let order: Int
    /// How it went.
    public let outcome: QuizOutcome

    /// The answer at `order` on `day`, as `outcome` says it went.
    public init(day: DayNumber, order: Int, outcome: QuizOutcome) {
        self.day = day
        self.order = order
        self.outcome = outcome
    }
}

/// The one rule of a quiz day's standings at its end: each topic's
/// standing at the end of the day before, with the day's answers taken in
/// the order asked, as the quiz rates them (``QuizStanding/answering(_:right:)``),
/// each topic's misses counted on, and the day's answers the quiz names
/// and its right ones counted. An answer of a topic or rank the
/// quiz no longer names counts for nothing, as the quiz's records leave
/// it out; one left unanswered, or of an outcome no build names, is a
/// miss that moves no rating. A question's latest answer is its last in
/// the order asked. Two answers at one place, which the app never keeps
/// and the order rule flags, are taken in the order of their stored
/// values, never as a fetch returns them, which varies, so every fold of
/// them agrees. Total: no throws, no preconditions, no calendar.
public enum QuizStandingsFold {
    /// Every topic's standing and misses before any answer.
    public static let start = QuizDayFacts(
        standings: Dictionary(
            uniqueKeysWithValues: QuizTopic.allCases.map { ($0, QuizStanding.start) }),
        misses: Dictionary(uniqueKeysWithValues: QuizTopic.allCases.map { ($0, 0) }),
        answerCount: 0, namedAnswerCount: 0, rightAnswerCount: 0)

    /// The day `answers` make of `previous`, the end of the day before:
    /// its answers in the order asked.
    public static func fold(_ previous: QuizDayFacts, answers: [AnswerFacts]) -> QuizDayFacts {
        var facts = QuizDayFacts(
            standings: start.standings.merging(previous.standings) { _, kept in kept },
            misses: start.misses.merging(previous.misses) { _, kept in kept },
            answerCount: answers.count, namedAnswerCount: 0, rightAnswerCount: 0)
        for answer in asked(answers) {
            guard let topic = answer.topic, let rank = answer.rank else { continue }
            facts.namedAnswerCount += 1
            if answer.outcome == .right {
                facts.rightAnswerCount += 1
            } else {
                facts.misses[topic, default: 0] += 1
            }
            guard answer.outcome != .unanswered else { continue }
            facts.standings[topic] = facts.standings[topic, default: .start].answering(
                rank, right: answer.outcome == .right)
        }
        return facts
    }

    /// Each question's last answer of `answers`, `day`'s, in the order
    /// asked; none of a topic or rank the quiz no longer names.
    public static func latest(
        of answers: [AnswerFacts], on day: DayNumber
    ) -> [String:
        QuizLatestAnswer]
    {
        Dictionary(
            asked(answers).compactMap { answer in
                guard answer.topic != nil, answer.rank != nil else { return nil }
                return (
                    answer.facts.questionID,
                    QuizLatestAnswer(day: day, order: answer.facts.order, outcome: answer.outcome)
                )
            },
            uniquingKeysWith: { _, later in later })
    }

    /// `answers` in the order asked, each read as the quiz names it; two at
    /// one place in the order of their stored values.
    static func asked(_ answers: [AnswerFacts]) -> [ReadAnswer] {
        answers.sorted(by: comesFirst).map { ReadAnswer(facts: $0) }
    }

    /// Whether `answer` was asked before `other`: by place, then by its
    /// stored values.
    private static func comesFirst(_ answer: AnswerFacts, _ other: AnswerFacts) -> Bool {
        (answer.order, answer.questionID, answer.topic, answer.rank, answer.outcome)
            < (other.order, other.questionID, other.topic, other.rank, other.outcome)
    }

    /// An answer as the quiz names its parts: nil for a topic or rank it
    /// no longer names, and an outcome it doesn't name read as left.
    struct ReadAnswer {
        /// The answer as kept.
        let facts: AnswerFacts

        /// Its topic, if the quiz names it.
        var topic: QuizTopic? { QuizTopic(rawValue: facts.topic) }
        /// Its rank, if the quiz names it.
        var rank: QuizRank? { QuizRank(rawValue: facts.rank) }
        /// How it went; left, for an outcome no build names.
        var outcome: QuizOutcome { QuizOutcome(rawValue: facts.outcome) ?? .unanswered }
    }
}
