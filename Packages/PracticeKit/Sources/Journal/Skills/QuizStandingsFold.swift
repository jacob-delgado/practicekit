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

/// A quiz day as its end leaves it: each topic's standing, and how many
/// answers the day holds.
public struct QuizDayFacts: Equatable, Sendable {
    /// Each topic's standing after the day's answers.
    public var standings: [QuizTopic: QuizStanding]
    /// The day's answers, every one kept.
    public var answerCount: Int

    /// `standings`, after `answerCount` answers.
    public init(standings: [QuizTopic: QuizStanding], answerCount: Int) {
        self.standings = standings
        self.answerCount = answerCount
    }
}

/// The one rule of a quiz day's standings at its end: each topic's
/// standing at the end of the day before, with the day's answers taken in
/// the order asked, as the quiz rates them (``QuizStanding/answering(_:right:)``).
/// An answer left unanswered, or of a topic or rank the quiz no longer
/// names, moves nothing, as the quiz's records leave it out. Total: no
/// throws, no preconditions, no calendar.
public enum QuizStandingsFold {
    /// Every topic's standing before any answer.
    public static let start = Dictionary(
        uniqueKeysWithValues: QuizTopic.allCases.map { ($0, QuizStanding.start) })

    /// The day `answers` make of `previous`, every topic's standing at the
    /// end of the day before: its answers in their order, those at one
    /// order in the order given.
    public static func fold(
        _ previous: [QuizTopic: QuizStanding], answers: [AnswerFacts]
    ) -> QuizDayFacts {
        var standings = start.merging(previous) { _, kept in kept }
        for answer in answers.enumerated().sorted(by: inOrderAsked).map(\.element) {
            guard let topic = QuizTopic(rawValue: answer.topic),
                let rank = QuizRank(rawValue: answer.rank),
                let outcome = QuizOutcome(rawValue: answer.outcome), outcome != .unanswered
            else { continue }
            standings[topic] = standings[topic, default: .start].answering(
                rank, right: outcome == .right)
        }
        return QuizDayFacts(standings: standings, answerCount: answers.count)
    }

    private static func inOrderAsked(
        _ lhs: (offset: Int, element: AnswerFacts), _ rhs: (offset: Int, element: AnswerFacts)
    ) -> Bool {
        (lhs.element.order, lhs.offset) < (rhs.element.order, rhs.offset)
    }
}
