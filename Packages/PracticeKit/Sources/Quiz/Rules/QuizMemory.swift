import Foundation
import PracticeVocabulary

/// What the planner remembers of a person's earlier answers: each
/// question's latest, each topic's misses ever, and each topic's last
/// ten. Worked out from every answer (``init(history:)``), or read from
/// what the journal keeps of them; the two are the same.
public struct QuizMemory: Equatable, Sendable {
    /// A question's latest answer: its quiz's day, and how it went.
    public struct Seen: Equatable, Sendable {
        /// The quiz's day (its start).
        public let day: Date
        /// Right, wrong or unanswered.
        public let outcome: QuizOutcome

        /// An answer on `day` that went as `outcome` says.
        public init(day: Date, outcome: QuizOutcome) {
            self.day = day
            self.outcome = outcome
        }
    }

    /// Each question's latest answer, by its id.
    public let seen: [String: Seen]
    /// Each topic's answers that weren't right, ever: wrong or left.
    public let misses: [QuizTopic: Int]
    /// Each topic's last ten answers' outcomes, oldest first.
    public let lastTen: [QuizTopic: [QuizOutcome]]

    /// Every question's latest answer `seen`, every topic's `misses` (none
    /// where it has none) and its last ten outcomes, oldest first.
    public init(
        seen: [String: Seen], misses: [QuizTopic: Int], lastTen: [QuizTopic: [QuizOutcome]]
    ) {
        self.seen = seen
        self.misses = Dictionary(
            uniqueKeysWithValues: QuizTopic.allCases.map { ($0, misses[$0] ?? 0) })
        self.lastTen = Dictionary(
            uniqueKeysWithValues: QuizTopic.allCases.map {
                ($0, Array((lastTen[$0] ?? []).suffix(Self.recentAnswers)))
            })
    }

    /// What `history` leaves to remember, in the order asked: by day,
    /// then order, two at one place in the order given.
    public init(history: [QuizAnswerRecord]) {
        let asked = history.sorted(by: QuizRating.asked)
        self.init(
            seen: Dictionary(
                asked.map { ($0.questionID, Seen(day: $0.day, outcome: $0.outcome)) },
                uniquingKeysWith: { _, later in later }),
            misses: Dictionary(grouping: asked.filter { $0.outcome != .right }, by: \.topic)
                .mapValues(\.count),
            lastTen: Dictionary(grouping: asked, by: \.topic).mapValues { $0.map(\.outcome) })
    }

    /// How many of a topic's latest answers say how it is going lately.
    public static let recentAnswers = 10
}
