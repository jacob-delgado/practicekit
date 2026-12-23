import Foundation

/// The five things the Daily Quiz asks about; each has its own rank.
public enum QuizTopic: String, CaseIterable, Sendable, Codable, Comparable {
    case fretboard
    case keysAndScales
    case circleOfFifths
    case chords
    case earTraining

    /// How the topic reads on screen.
    public var title: String {
        switch self {
        case .fretboard: "Fretboard"
        case .keysAndScales: "Keys & Scales"
        case .circleOfFifths: "Circle of Fifths"
        case .chords: "Chords"
        case .earTraining: "Ear Training"
        }
    }

    /// In the order the quiz lists topics.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        allCases.firstIndex(of: lhs) ?? 0 < allCases.firstIndex(of: rhs) ?? 0
    }
}

/// How hard a question is, and how far a student has come in a topic.
/// The journal keeps a rank as its number, so each is written out.
public enum QuizRank: Int, CaseIterable, Sendable, Codable, Comparable {
    case beginner = 1
    case developing = 2
    case intermediate = 3
    case advanced = 4
    case expert = 5

    /// How the rank reads on screen.
    public var title: String {
        switch self {
        case .beginner: "Beginner"
        case .developing: "Developing"
        case .intermediate: "Intermediate"
        case .advanced: "Advanced"
        case .expert: "Expert"
        }
    }

    /// The rank above, or nil at Expert.
    public var next: QuizRank? { QuizRank(rawValue: rawValue + 1) }

    /// Easier ranks first.
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// A student's Elo rating in one topic, as on the GRE: a right answer
/// raises it, more for a hard question; a miss lowers it, more for an easy
/// one; and the next question is picked near it.
public struct QuizStanding: Hashable, Sendable {
    /// Where everyone starts: the middle of Beginner.
    public static let start = QuizStanding(rating: 800, answered: 0, best: .beginner)

    /// The rating.
    public private(set) var rating: Double
    /// Questions answered in the topic so far.
    public private(set) var answered: Int
    /// The highest rank the rating has reached.
    public private(set) var best: QuizRank

    /// A standing; mostly for tests.
    public init(rating: Double, answered: Int, best: QuizRank) {
        self.rating = rating
        self.answered = answered
        self.best = best
    }

    /// A question's fixed rating: Beginner 800 up to Expert 1600.
    public static func rating(of rank: QuizRank) -> Double { Double(600 + 200 * rank.rawValue) }

    /// The rank a rating falls in: Beginner below 900, then a band every
    /// 200 points, Expert from 1500.
    public static func band(_ rating: Double) -> QuizRank {
        switch rating {
        case ..<900: .beginner
        case ..<1100: .developing
        case ..<1300: .intermediate
        case ..<1500: .advanced
        default: .expert
        }
    }

    /// The rank shown: the rating's band, but never more than one rank
    /// below the best reached, so a bad day can't undo weeks of work.
    public var rank: QuizRank {
        let floor = QuizRank(rawValue: best.rawValue - 1) ?? .beginner
        return max(Self.band(rating), floor)
    }

    /// The rating `rank`'s band begins at; nil for Beginner, which has no
    /// floor.
    package static func bandStart(of rank: QuizRank) -> Double? {
        rank == .beginner ? nil : Double(700 + 200 * (rank.rawValue - 1))
    }

    /// The chance of answering a question of `rank` right, as Elo expects.
    public func expected(at rank: QuizRank) -> Double {
        1 / (1 + pow(10, (Self.rating(of: rank) - rating) / 400))
    }

    /// The standing after answering a question of `rank`. It moves faster
    /// over a topic's first 20 answers, while it is still finding its level.
    public func answering(_ rank: QuizRank, right: Bool) -> QuizStanding {
        let factor: Double = answered < 20 ? 48 : 32
        let next = rating + factor * ((right ? 1 : 0) - expected(at: rank))
        return QuizStanding(
            rating: next, answered: answered + 1, best: max(best, Self.band(next)))
    }

    /// The rank whose questions sit nearest the rating: what to ask next.
    public var nextRank: QuizRank {
        QuizRank.allCases.min {
            abs(Self.rating(of: $0) - rating) < abs(Self.rating(of: $1) - rating)
        } ?? .beginner
    }
}
