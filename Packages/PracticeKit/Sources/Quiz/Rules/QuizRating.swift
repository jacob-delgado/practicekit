import Foundation
import PracticeVocabulary

/// One question as the journal keeps it: when, which, at what rank, and
/// how it went.
public struct QuizAnswerRecord: Hashable, Sendable {
    /// The quiz's day (its start).
    public let day: Date
    /// Its place in the day's quiz, from 0.
    public let order: Int
    /// The question's ``QuizQuestion/id``.
    public let questionID: String
    /// Its topic.
    public let topic: QuizTopic
    /// Its rank.
    public let rank: QuizRank
    /// Right, wrong or unanswered.
    public let outcome: QuizOutcome
    /// How long it took, in seconds.
    public let seconds: Double

    /// A record of one question.
    public init(
        day: Date, order: Int, questionID: String, topic: QuizTopic, rank: QuizRank,
        outcome: QuizOutcome, seconds: Double
    ) {
        self.day = day
        self.order = order
        self.questionID = questionID
        self.topic = topic
        self.rank = rank
        self.outcome = outcome
        self.seconds = seconds
    }
}

extension QuizStanding {
    /// Why the rank shown sits above its rating's band, whose line the
    /// chart draws below it: kept, one below the best reached. Nil when
    /// the rating is in its rank's band.
    public var keptRankSaid: String? {
        guard rank > Self.band(rating) else { return nil }
        return
            "Kept at \(rank.title): a bad day can't drop you more than one rank below your best."
    }
}

/// Standings derived from the journal's answers, never stored.
public enum QuizRating {
    /// Each topic's standing after `history`, answered questions only, in
    /// the order they were asked.
    public static func standings(from history: [QuizAnswerRecord]) -> [QuizTopic: QuizStanding] {
        var standings = Dictionary(
            uniqueKeysWithValues: QuizTopic.allCases.map { ($0, QuizStanding.start) })
        for record in history.sorted(by: asked) {
            guard record.outcome != .unanswered else { continue }
            standings[record.topic] = standings[record.topic]?.answering(
                record.rank, right: record.outcome == .right)
        }
        return standings
    }

    /// Each quiz day with every topic's rating at its end: for charting.
    public static func history(
        from records: [QuizAnswerRecord]
    ) -> [(day: Date, ratings: [QuizTopic: Double])] {
        let days = Set(records.map(\.day)).sorted()
        return days.map { day in
            let upTo = records.filter { $0.day <= day }
            return (day, standings(from: upTo).mapValues(\.rating))
        }
    }

    /// The rating charts' one scale, for every topic: from 700 or below
    /// the lowest of `ratings`, to 1,000 or above the highest, in whole
    /// hundreds. Shared, so equal slopes in two topics are equal changes,
    /// where each topic's own scale made them look alike.
    public static func chartDomain(_ ratings: [Double]) -> ClosedRange<Double> {
        let low = min(ratings.min() ?? 800, 700)
        let high = max(ratings.max() ?? 800, 1_000)
        return (low / 100).rounded(.down) * 100...(high / 100).rounded(.up) * 100
    }

    /// Where each rank with a band on a chart of `domain` begins, for its
    /// named mark: Beginner at the foot, as it has no floor, and each rank
    /// above it at its band's floor.
    public static func rankMarks(in domain: ClosedRange<Double>) -> [RankMark] {
        QuizRank.allCases.compactMap { rank in
            guard let start = QuizStanding.bandStart(of: rank) else {
                let beginnerEnds = QuizStanding.bandStart(of: .developing) ?? domain.upperBound
                return domain.lowerBound < beginnerEnds
                    ? RankMark(rank: rank, rating: domain.lowerBound) : nil
            }
            return domain.contains(start) ? RankMark(rank: rank, rating: start) : nil
        }
    }

    /// The order questions were asked in: by day, then place.
    static func asked(_ first: QuizAnswerRecord, _ second: QuizAnswerRecord) -> Bool {
        (first.day, first.order) < (second.day, second.order)
    }
}

/// Where a rank begins on a rating chart, for its named mark.
public struct RankMark: Equatable, Sendable {
    /// The rank.
    public let rank: QuizRank
    /// The rating its mark sits at.
    public let rating: Double

    /// `rank`'s mark at `rating`.
    public init(rank: QuizRank, rating: Double) {
        self.rank = rank
        self.rating = rating
    }
}

/// A topic's rating moved by a day's quiz, said against the ranks (docs/
/// design.md, *Daily Quiz*): "Up today, nearer Advanced", where "Up 43
/// today" gave points the screen otherwise hides, which mean nothing to
/// a novice.
public struct RatingChange: Equatable, Sendable {
    /// Which way a rating moved.
    public enum Direction: Equatable, Sendable {
        /// Higher.
        case up
        /// Lower.
        case down
    }

    /// The standing before the day's quiz.
    public let before: QuizStanding
    /// The standing after it.
    public let after: QuizStanding

    /// The move from `before` to `after`.
    public init(from before: QuizStanding, to after: QuizStanding) {
        self.before = before
        self.after = after
    }

    /// Which way it moved; nil for less than a whole point.
    public var direction: Direction? {
        switch (after.rating - before.rating).rounded() {
        case 0: nil
        case 0...: .up
        default: .down
        }
    }

    /// The move in words against the ranks: into a new rank, nearer the
    /// next, back toward a rank kept above its rating's band, or still in
    /// the same; nil when it didn't move.
    public var said: String? {
        switch direction {
        case nil: return nil
        case .up?:
            let rank = after.rank
            if rank > before.rank { return "Up today, into \(rank.title)" }
            if rank > QuizStanding.band(after.rating) {
                return "Up today, back toward \(rank.title)"
            }
            return rank.next.map { "Up today, nearer \($0.title)" }
                ?? "Up today, higher in \(rank.title)"
        case .down?:
            let rank = after.rank
            return rank < before.rank
                ? "Down today, into \(rank.title)" : "Down a little today, still \(rank.title)"
        }
    }
}
