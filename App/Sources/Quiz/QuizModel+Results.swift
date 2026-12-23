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
    /// last 30 days, whose answers are `recentAnswers`, as of `today`.
    init(
        _ sums: QuizSums, recentAnswers: [QuizAnswerRecord], today: DayNumber,
        calendar: Calendar
    ) {
        streak = QuizScoring.streak(
            Dictionary(sums.days.map { ($0.day, $0.right) }, uniquingKeysWith: max), today: today)
        recentDays = QuizScoring.days(from: recentAnswers)
        ratingPoints = QuizRecords.ratingPoints(sums.standings, calendar: calendar)
        quizDays = sums.days.count
    }
}

/// One topic's rating at the end of one day, for the charts.
struct RatingPoint: Identifiable, Equatable {
    let day: Date
    let topic: QuizTopic
    let rating: Double
    var id: String { "\(topic.rawValue)-\(day.timeIntervalSince1970)" }
}
