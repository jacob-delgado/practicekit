import Foundation

/// A day's quiz as it ended, for its results: its questions and how they
/// went.
public struct QuizResult: Equatable, Sendable {
    /// The questions, in order.
    public let asked: [QuizRun.Asked]

    /// The questions of a quiz as it ended.
    public init(asked: [QuizRun.Asked]) {
        self.asked = asked
    }

    /// Right answers, out of the day's ten.
    public var score: Int { asked.filter { $0.outcome == .right }.count }

    /// The questions the quiz ended before they were answered: missed in
    /// the score, though they don't move the rating.
    public var unanswered: Int { asked.filter { $0.outcome == .unanswered }.count }

    /// The day's points, bonus included.
    public var points: Int {
        asked.reduce(0) {
            $0
                + QuizScoring.points(
                    rank: $1.item.question.rank, outcome: $1.outcome ?? .unanswered,
                    seconds: $1.seconds)
        }
    }

    /// Time spent answering.
    public var seconds: Double { asked.reduce(0) { $0 + $1.seconds } }
}
