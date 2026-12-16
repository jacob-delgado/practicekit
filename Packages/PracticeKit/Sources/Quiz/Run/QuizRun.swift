import Foundation
import PracticeVocabulary

/// Today's Daily Quiz under way: the questions put so far, the last of
/// them showing, and the ratings as each answer moves them. Each question
/// is chosen as it is reached, near its topic's rating as it stands then.
/// A run always has a question showing, so a quiz under way can't be
/// without one; it ends when its last is answered, or early, by leaving.
public struct QuizRun: Sendable {
    /// A question as put, and how it went.
    public struct Asked: Identifiable, Equatable, Sendable {
        /// How a question went.
        public enum Answer: Equatable, Sendable {
            /// Showing, not answered yet.
            case waiting
            /// Answered, right or not, `seconds` after it showed: with
            /// `choice`, by its index, or nil for a choice read back that
            /// the question no longer has.
            case answered(choice: Int?, right: Bool, seconds: Double)
            /// Not answered, the quiz left `seconds` after it showed.
            case left(seconds: Double)
        }

        /// Its place in the day's quiz, from 0.
        public let order: Int
        /// The question and its choices.
        public let item: QuizItem
        /// The ear-training root, kept for replays.
        public let root: Int
        /// How it went.
        public internal(set) var answer: Answer
        /// Its place.
        public var id: Int { order }

        /// The question `item` at `order`, heard on `root`, gone as
        /// `answer` says.
        public init(order: Int, item: QuizItem, root: Int, answer: Answer = .waiting) {
            self.order = order
            self.item = item
            self.root = root
            self.answer = answer
        }

        /// How it went, as the journal and the score count it; nil while
        /// it waits.
        public var outcome: QuizOutcome? {
            switch answer {
            case .waiting: nil
            case .answered(_, let right, _): right ? .right : .wrong
            case .left: .unanswered
            }
        }

        /// The choice given, by its index, if one was.
        public var choice: Int? {
            if case .answered(let choice, _, _) = answer { choice } else { nil }
        }

        /// Seconds spent on it: none while it waits.
        public var seconds: Double {
            switch answer {
            case .waiting: 0
            case .answered(_, _, let seconds), .left(let seconds): seconds
            }
        }
    }

    /// What ``next(at:root:)`` did.
    public enum Next: Equatable, Sendable {
        /// Put another question.
        case asking
        /// None left: the last was answered, so the run is over.
        case over
    }

    /// What the question showing has no use for.
    public enum Refusal: Error, Equatable, Sendable {
        /// An answer to a question already answered.
        case answered
        /// Next before the question showing is answered.
        case notAnswered
        /// A choice the question doesn't have.
        case noSuchChoice
    }

    private var planner: QuizPlanner
    private let slots: [QuizSlot]
    /// The questions put so far, in order: never none.
    public private(set) var asked: [Asked]
    /// Each topic's rating now.
    public private(set) var standings: [QuizTopic: QuizStanding]
    /// When the question showing was put.
    public private(set) var shownAt: Date
    /// When the question showing's sound last played, if it has played.
    private var lastPlayedAt: Date?

    /// The question showing.
    public var current: Asked { asked[asked.count - 1] }

    /// Today's run from `planner`, the ratings standing as `standings`:
    /// its first question put at `now`, heard on `root`; nil when the
    /// planner has no question for the day.
    public static func start(
        planner: QuizPlanner, standings: [QuizTopic: QuizStanding], at now: Date, root: Int
    ) -> QuizRun? {
        var planner = planner
        let slots = planner.slots()
        guard let first = slots.first else { return nil }
        let item = planner.next(for: first, standing: standings[first.topic] ?? .start)
        return QuizRun(
            planner: planner, slots: slots, asked: [Asked(order: 0, item: item, root: root)],
            standings: standings, shownAt: now)
    }

    private init(
        planner: QuizPlanner, slots: [QuizSlot], asked: [Asked],
        standings: [QuizTopic: QuizStanding], shownAt: Date
    ) {
        self.planner = planner
        self.slots = slots
        self.asked = asked
        self.standings = standings
        self.shownAt = shownAt
    }

    /// The question showing's sound played at `now`: its time to answer
    /// counts from then.
    public mutating func played(at now: Date) {
        lastPlayedAt = now
    }

    /// Answers the question showing with choice `index` at `now`, which
    /// moves its topic's rating; returns it as answered, to keep.
    public mutating func answer(_ index: Int, at now: Date) throws(Refusal) -> Asked {
        var question = current
        guard question.answer == .waiting else { throw .answered }
        guard question.item.choices.indices.contains(index) else { throw .noSuchChoice }
        let right = index == question.item.answerIndex
        question.answer = .answered(choice: index, right: right, seconds: secondsToAnswer(at: now))
        asked[asked.count - 1] = question
        let topic = question.item.question.topic
        standings[topic] = (standings[topic] ?? .start).answering(
            question.item.question.rank, right: right)
        return question
    }

    /// Puts the next question at `now`, heard on `root`, once the one
    /// showing is answered; after the last, none, and the run is over.
    public mutating func next(at now: Date, root: Int) throws(Refusal) -> Next {
        guard current.answer != .waiting else { throw .notAnswered }
        guard asked.count < slots.count else { return .over }
        let slot = slots[asked.count]
        let item = planner.next(for: slot, standing: standings[slot.topic] ?? .start)
        asked.append(Asked(order: asked.count, item: item, root: root))
        shownAt = now
        lastPlayedAt = nil
        return .asking
    }

    /// Leaves the run at `now`, which ends it: the question showing, if
    /// unanswered, and the rest, chosen as they would have been, count as
    /// unanswered. Returns them, to keep. Never refused: leaving a run
    /// left already leaves nothing more.
    public mutating func leave(at now: Date) -> [Asked] {
        var left: [Asked] = []
        if current.answer == .waiting {
            asked[asked.count - 1].answer = .left(seconds: secondsToAnswer(at: now))
            left.append(current)
        }
        while asked.count < slots.count {
            let slot = slots[asked.count]
            let item = planner.next(for: slot, standing: standings[slot.topic] ?? .start)
            let question = Asked(order: asked.count, item: item, root: 0, answer: .left(seconds: 0))
            asked.append(question)
            left.append(question)
        }
        return left
    }

    /// The question showing's time to answer by `now`.
    private func secondsToAnswer(at now: Date) -> Double {
        QuizScoring.secondsToAnswer(shownAt: shownAt, lastPlayedAt: lastPlayedAt, answeredAt: now)
    }
}
