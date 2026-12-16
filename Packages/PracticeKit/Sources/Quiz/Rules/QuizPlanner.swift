import Foundation
import PracticeVocabulary

/// A question as it is put: three wrong choices drawn, all shuffled.
public struct QuizItem: Hashable, Sendable {
    /// The question.
    public let question: QuizQuestion
    /// The choices in the order shown.
    public let choices: [String]
    /// Where the right answer is among them.
    public let answerIndex: Int
    /// Whether it reviews older material rather than adapting to the rating.
    public let isReview: Bool

    /// A question with its choices in order.
    public init(question: QuizQuestion, choices: [String], answerIndex: Int, isReview: Bool) {
        self.question = question
        self.choices = choices
        self.answerIndex = answerIndex
        self.isReview = isReview
    }
}

/// One of the day's ten: its topic, and whether it reviews.
public struct QuizSlot: Hashable, Sendable {
    /// The topic.
    public let topic: QuizTopic
    /// Whether it reviews older material.
    public let isReview: Bool

    /// A slot.
    public init(topic: QuizTopic, isReview: Bool) {
        self.topic = topic
        self.isReview = isReview
    }
}

/// Chooses the day's quiz: which topics, then each question as it is
/// reached, near the topic's rating as it stands after the answers so far,
/// so the quiz gets harder after a right answer and easier after a miss.
public struct QuizPlanner: Sendable {
    /// Questions a day.
    public static let length = 10
    /// Of them, reviewing older material.
    public static let reviews = 3
    /// At most this many questions never seen before, while there is
    /// familiar material to ask instead.
    public static let newPerDay = 3

    private let bank: [QuizQuestion]
    private let seen: [String: (day: Date, outcome: QuizOutcome)]
    private let learnedCards: Set<String>
    private let history: [QuizAnswerRecord]
    private let today: Date
    private var random: QuizRandom
    /// Questions already put today.
    public private(set) var asked: Set<String> = []
    private var newToday = 0

    /// A planner for `today`, knowing every earlier answer and which flash
    /// cards are learned (box 2 or higher).
    public init(
        bank: [QuizQuestion] = QuizBank.all, history: [QuizAnswerRecord], learnedCards: Set<String>,
        today: Date, seed: UInt64
    ) {
        self.bank = bank
        self.history = history
        self.learnedCards = learnedCards
        self.today = today
        random = QuizRandom(seed: seed)
        var seen: [String: (day: Date, outcome: QuizOutcome)] = [:]
        for record in history.sorted(by: QuizRating.asked) {
            seen[record.questionID] = (record.day, record.outcome)
        }
        self.seen = seen
    }

    /// The day's ten: every topic once near its rating, two more for the
    /// topics doing worst lately, and three reviews leaning to the topics
    /// missed most; shuffled.
    public mutating func slots() -> [QuizSlot] {
        let adaptive = QuizTopic.allCases + weakest(count: Self.length - Self.reviews - 5)
        var slots = adaptive.map { QuizSlot(topic: $0, isReview: false) }
        let topics = QuizTopic.allCases
        let weights = topics.map { Double(1 + misses(in: $0)) }
        for _ in 0..<Self.reviews {
            let topic = Self.pick(topics, weights: weights, using: &random)
            slots.append(QuizSlot(topic: topic, isReview: true))
        }
        slots.shuffle(using: &random)
        return slots
    }

    /// The question for `slot`, chosen now from `standing`.
    public mutating func next(for slot: QuizSlot, standing: QuizStanding) -> QuizItem {
        let question =
            slot.isReview
            ? review(in: slot.topic, standing: standing) : adaptive(slot.topic, standing)
        asked.insert(question.id)
        if isNew(question) { newToday += 1 }
        return item(question, isReview: slot.isReview)
    }

    // MARK: Choosing

    private func isNew(_ question: QuizQuestion) -> Bool {
        seen[question.id] == nil && !(question.cardID.map(learnedCards.contains) ?? false)
    }

    private func days(since day: Date) -> Double {
        max(0, today.timeIntervalSince(day) / 86_400)
    }

    /// How much a question is wanted near the rating: a recent miss most,
    /// then familiar ones the longer they've waited; new ones a few a day.
    private func adaptiveWeight(_ question: QuizQuestion) -> Double {
        if let last = seen[question.id] {
            return last.outcome == .right ? 0.3 + min(days(since: last.day), 30) / 10 : 3
        }
        if isNew(question) { return newToday < Self.newPerDay ? 1 : 0 }
        return 1  // learned as a flash card
    }

    private mutating func adaptive(_ topic: QuizTopic, _ standing: QuizStanding) -> QuizQuestion {
        let target = standing.nextRank
        let order =
            [target]
            + QuizRank.allCases.filter { $0 != target }.sorted {
                abs($0.rawValue - target.rawValue) < abs($1.rawValue - target.rawValue)
            }
        for rank in order {
            let candidates = bank.filter {
                $0.topic == topic && $0.rank == rank && !asked.contains($0.id)
            }
            if !candidates.isEmpty {
                let weights = candidates.map(adaptiveWeight)
                return Self.pick(candidates, weights: weights, using: &random)
            }
        }
        return bank[0]
    }

    /// Review: what was missed before, then what has waited longest, at or
    /// below the topic's rank; with nothing seen yet, an easier question.
    private mutating func review(in topic: QuizTopic, standing: QuizStanding) -> QuizQuestion {
        let candidates = bank.filter {
            $0.topic == topic && $0.rank <= standing.rank && seen[$0.id] != nil
                && !asked.contains($0.id)
        }
        if !candidates.isEmpty {
            let weights = candidates.map { question -> Double in
                guard let last = seen[question.id] else { return 0 }
                return last.outcome == .right ? 0.2 + min(days(since: last.day), 60) / 10 : 5
            }
            return Self.pick(candidates, weights: weights, using: &random)
        }
        let easier = QuizStanding(
            rating: QuizStanding.rating(
                of: QuizRank(rawValue: standing.nextRank.rawValue - 1) ?? .beginner),
            answered: standing.answered, best: standing.best)
        return adaptive(topic, easier)
    }

    /// The `count` topics with the lowest share right over their last ten
    /// answers; a topic not yet answered counts as half right.
    private mutating func weakest(count: Int) -> [QuizTopic] {
        let shares = Dictionary(
            uniqueKeysWithValues: QuizTopic.allCases.map { topic in
                let recent = history.filter { $0.topic == topic }.sorted(by: QuizRating.asked)
                    .suffix(10)
                let share =
                    recent.isEmpty
                    ? 0.5
                    : Double(recent.filter { $0.outcome == .right }.count) / Double(recent.count)
                return (topic, share)
            })
        let tieBreak = QuizTopic.allCases.shuffled(using: &random)
        return tieBreak.sorted { shares[$0] ?? 0 < shares[$1] ?? 0 }.prefix(count).map(\.self)
    }

    private func misses(in topic: QuizTopic) -> Int {
        history.filter { $0.topic == topic && $0.outcome != .right }.count
    }

    /// One of `items`, more likely the heavier its weight; any of them
    /// when every weight is 0.
    private static func pick<T>(
        _ items: [T], weights: [Double], using random: inout QuizRandom
    ) -> T {
        let total = weights.reduce(0) { $0 + max(0, $1) }
        guard total > 0 else { return items[Int.random(in: 0..<items.count, using: &random)] }
        var point = Double.random(in: 0..<total, using: &random)
        for (item, weight) in zip(items, weights) {
            if point < max(0, weight) { return item }
            point -= max(0, weight)
        }
        return items[items.count - 1]
    }

    /// The question with three of its wrong choices, shuffled; two
    /// answers, True and False or the two a prompt names, always in their
    /// order.
    private mutating func item(_ question: QuizQuestion, isReview: Bool) -> QuizItem {
        let choices: [String]
        if let fixed = question.fixedChoices {
            choices = fixed
        } else {
            let wrong = Array(question.choices.dropFirst()).shuffled(using: &random).prefix(3)
            choices = ([question.answer] + wrong).shuffled(using: &random)
        }
        return QuizItem(
            question: question, choices: choices,
            answerIndex: choices.firstIndex(of: question.answer) ?? 0, isReview: isReview)
    }
}

/// A seeded random number generator (SplitMix64): the same day and person
/// always give the same quiz.
public struct QuizRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    /// A generator starting from `seed`.
    public init(seed: UInt64) {
        state = seed
    }

    /// The seed for `person`'s quiz on `day`, the same on every launch.
    public static func seed(day: Date, person: UUID) -> UInt64 {
        // FNV-1a: stable across launches, unlike Swift's own hashing.
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in "\(Int(day.timeIntervalSince1970))|\(person.uuidString)".utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        return hash
    }

    /// The next 64 random bits.
    public mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xbf58_476d_1ce4_e5b9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94d0_49bb_1331_11eb
        return mixed ^ (mixed >> 31)
    }
}
