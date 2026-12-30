import Foundation
import Journal
import PracticeVocabulary
import Quiz

/// What the results and charts show.
extension QuizModel {
    /// Today's results, once the quiz is done.
    var result: QuizResult? {
        if case .done(let result) = phase { result } else { nil }
    }

    /// How today's quiz moved `topic`'s rating.
    func change(in topic: QuizTopic) -> RatingChange {
        RatingChange(from: startingStandings[topic] ?? .start, to: standings[topic] ?? .start)
    }
}

/// The streak, the last 30 days and the rating charts, worked out once.
struct QuizSummary {
    var streak = QuizScoring.Streak(current: 0, longest: 0, perfect: 0)
    var recentDays: [QuizScoring.Day] = []
    var ratingPoints: [RatingPoint] = []
    /// Days with a quiz ever, the 30 days' charts' or not.
    var quizDays = 0
}

extension QuizSummary {
    /// The summary of `sums`, read with standings from the first of the
    /// last 30 days, whose answers are `recentAnswers`, with `streak`,
    /// counted apart (``streak(earlier:recent:today:)``).
    init(
        _ sums: QuizSums, recentAnswers: [QuizAnswerRecord], streak: QuizScoring.Streak,
        calendar: Calendar
    ) {
        self.streak = streak
        recentDays = QuizScoring.days(from: recentAnswers)
        ratingPoints = QuizRecords.ratingPoints(sums.standings, calendar: calendar)
        quizDays = sums.dayCount
    }

    /// The streak as of `today` over every day's score: `earlier`'s,
    /// read before the last 30 days, and `recent`'s, from them on.
    static func streak(
        earlier: [QuizDayScore], recent: [QuizDayScore], today: DayNumber
    ) -> QuizScoring.Streak {
        QuizScoring.streak(
            Dictionary((earlier + recent).map { ($0.day, $0.right) }, uniquingKeysWith: max),
            today: today)
    }
}

/// The scores of the days before the 30 the quiz's open reads, which
/// only the streak needs: a decade of them read with the open held the
/// main actor past the bar, so they are read a span of days a turn
/// after it, once for each first day of the 30.
enum EarlierQuizScores {
    /// Not read yet, or its read failed.
    case unread
    /// Being read by `task`: the days before `before`, the first of the 30.
    case reading(before: DayNumber, task: Task<Void, Never>)
    /// The scores of the days before `before`, oldest first.
    case read(before: DayNumber, scores: [QuizDayScore])
}

/// One topic's rating at the end of one day, for the charts.
struct RatingPoint: Identifiable, Equatable {
    let day: Date
    let topic: QuizTopic
    let rating: Double
    var id: String { "\(topic.rawValue)-\(day.timeIntervalSince1970)" }
}
