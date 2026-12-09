import Foundation

/// Points and streaks. Time only ever adds a bonus; slow is never punished.
public enum QuizScoring {
    /// A right answer's points: 10 for Beginner up to 50 for Expert, plus
    /// 50% within 10 seconds or 25% within 20. Wrong or unanswered is 0,
    /// never less.
    public static func points(rank: QuizRank, outcome: QuizOutcome, seconds: Double) -> Int {
        guard outcome == .right else { return 0 }
        let base = Double(10 * rank.rawValue)
        let bonus = seconds <= 10 ? 0.5 : seconds <= 20 ? 0.25 : 0
        return Int((base * (1 + bonus)).rounded())
    }

    /// The seconds a question took to answer: from when it was shown, or
    /// for one heard, from its last playing, so listening again, the habit
    /// an ear question wants, never costs its bonus.
    public static func secondsToAnswer(
        shownAt: Date, lastPlayedAt: Date?, answeredAt: Date
    ) -> Double {
        answeredAt.timeIntervalSince(max(shownAt, lastPlayedAt ?? shownAt))
    }

    /// One day's quiz in sum.
    public struct Day: Hashable, Sendable {
        /// The day.
        public let day: Date
        /// Right answers, out of 10.
        public let score: Int
        /// Questions answered, right or wrong; fewer than 10 on a day the
        /// quiz was left early.
        public let answered: Int
        /// Points, bonus included.
        public let points: Int
        /// Time spent answering, in seconds.
        public let seconds: Double

        /// Whether the quiz was left early that day, so its score is not
        /// out of 10.
        public var wasStopped: Bool { answered < QuizPlanner.length }

        /// A day's sum: `answered` questions, all 10 unless it was left early.
        public init(
            day: Date, score: Int, answered: Int = QuizPlanner.length, points: Int,
            seconds: Double
        ) {
            self.day = day
            self.score = score
            self.answered = answered
            self.points = points
            self.seconds = seconds
        }
    }

    /// Each quiz day's score, points and time, oldest first.
    public static func days(from records: [QuizAnswerRecord]) -> [Day] {
        Dictionary(grouping: records, by: \.day).map { day, answers in
            Day(
                day: day, score: answers.filter { $0.outcome == .right }.count,
                answered: answers.filter { $0.outcome != .unanswered }.count,
                points: answers.reduce(0) {
                    $0 + points(rank: $1.rank, outcome: $1.outcome, seconds: $1.seconds)
                },
                seconds: answers.reduce(0) { $0 + $1.seconds })
        }
        .sorted { $0.day < $1.day }
    }

    /// Why a chart of quiz days draws no line: a line needs two days.
    public enum Shortfall: Hashable, Sendable {
        /// Fewer than two days of quizzes ever.
        case notEnoughYet
        /// Two or more days of quizzes, but only `days` (0 or 1) in the
        /// range shown.
        case fewInRange(days: Int)
    }

    /// Why `daysShown` of `daysEver` quiz days draw no line; nil when they
    /// do.
    public static func shortfall(daysShown: Int, daysEver: Int) -> Shortfall? {
        guard daysShown < 2 else { return nil }
        return daysEver < 2 ? .notEnoughYet : .fewInRange(days: daysShown)
    }

    /// Days in a row the quiz was taken, at any score.
    public struct Streak: Hashable, Sendable {
        /// The run up to today, alive until a whole day is missed: not
        /// having taken today's quiz yet keeps yesterday's run.
        public let current: Int
        /// The longest run ever.
        public let longest: Int
        /// Days that scored 10 out of 10.
        public let perfect: Int

        /// A streak: the current run, the longest, and perfect 10s.
        public init(current: Int, longest: Int, perfect: Int) {
            self.current = current
            self.longest = longest
            self.perfect = perfect
        }
    }

    /// The streak of `days` as of `today`.
    public static func streak(
        _ days: [Day], today: Date, calendar: Calendar = .current
    ) -> Streak {
        let taken = Set(days.map { calendar.startOfDay(for: $0.day) })
        let sorted = taken.sorted()
        var longest = 0
        var run = 0
        var previous: Date?
        for day in sorted {
            let follows = previous.map { calendar.date(byAdding: .day, value: 1, to: $0) == day }
            run = follows == true ? run + 1 : 1
            longest = max(longest, run)
            previous = day
        }
        let start = calendar.startOfDay(for: today)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        var current = 0
        var cursor = taken.contains(start) ? start : yesterday
        while taken.contains(cursor) {
            current += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        return Streak(
            current: current, longest: longest, perfect: days.filter { $0.score == 10 }.count)
    }
}
