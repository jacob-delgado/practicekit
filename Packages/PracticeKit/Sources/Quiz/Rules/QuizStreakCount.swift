import PracticeVocabulary

/// The quiz streak while its days are read in two parts: the last 30 with
/// the quiz's open, and the days before them apart, a span of days a
/// turn, as a decade of them read at once held the main actor past the
/// bar. Until both parts are in, the streak is ``Shown/counting``, so a
/// person with years of quizzes never sees a streak of 0 days, and once
/// the earlier days' read fails it is ``Shown/unavailable``.
public enum QuizStreakCount: Equatable, Sendable {
    /// The days before the 30 haven't been asked for.
    case unread
    /// The days before `before`, the first of the 30, are being read.
    case reading(before: DayNumber)
    /// The days before `before`, read: each one's score, by its day.
    case read(before: DayNumber, scores: [DayNumber: Int])
    /// The read of the days before `before` failed.
    case failed(before: DayNumber)

    /// The streak as the quiz shows it.
    public enum Shown: Equatable, Sendable {
        /// Its days aren't all read yet: nothing shows.
        case counting
        /// Counted from every day's score.
        case counted(QuizScoring.Streak)
        /// The days before the 30 couldn't be read: said so, never as a
        /// streak of 0 days.
        case unavailable
    }

    /// Whether the days before `first` are still to be read: never asked
    /// for, asked for with another first day, or their read failed, to be
    /// tried again.
    public func needsReading(before first: DayNumber) -> Bool {
        switch self {
        case .reading(let before), .read(let before, _): before != first
        case .unread, .failed: true
        }
    }

    /// A read of the days before a first day that a newer read took over:
    /// what it read, or its failure, is dropped.
    public struct Superseded: Error {}

    /// The count once the days before `first` are read as `scores`.
    /// Throws ``Superseded`` unless that read is the one under way.
    public func read(
        _ scores: [DayNumber: Int], before first: DayNumber
    ) throws(Superseded) -> Self {
        guard self == .reading(before: first) else { throw Superseded() }
        return .read(before: first, scores: scores)
    }

    /// The count once the read of the days before `first` failed. Throws
    /// ``Superseded`` unless that read is the one under way.
    public func failed(before first: DayNumber) throws(Superseded) -> Self {
        guard self == .reading(before: first) else { throw Superseded() }
        return .failed(before: first)
    }

    /// The streak as of `today`, the days from `first` on scored `recent`:
    /// counted once the days before `first` are read.
    public func shown(
        recent: [DayNumber: Int], from first: DayNumber, today: DayNumber
    ) -> Shown {
        switch self {
        case .read(let before, let scores) where before == first:
            .counted(
                QuizScoring.streak(
                    scores.merging(recent, uniquingKeysWith: Self.kept), today: today))
        case .failed(let before) where before == first: .unavailable
        case .unread, .reading, .read, .failed: .counting
        }
    }

    /// Each day's score of `days`, each a day and its answers right.
    public static func scores(
        _ days: some Sequence<(day: DayNumber, right: Int)>
    ) -> [DayNumber: Int] {
        Dictionary(days.lazy.map { ($0.day, $0.right) }, uniquingKeysWith: kept)
    }

    /// The score kept of a day read twice, as a day that ended between the
    /// two reads is: the higher, as no answer is ever taken back.
    private static func kept(_ one: Int, _ other: Int) -> Int {
        max(one, other)
    }
}
