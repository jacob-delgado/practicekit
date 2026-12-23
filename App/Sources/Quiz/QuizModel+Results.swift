import Foundation
import PracticeVocabulary
import Quiz

/// What the results and charts show, all derived from the answers.
extension QuizModel {
    /// Today's results, once the quiz is done.
    var result: QuizResult? {
        if case .done(let result) = phase { result } else { nil }
    }

    /// Works out the streak, the last 30 days and the rating charts from
    /// the answers, once each time they change.
    func summarize(now: Date = .now) {
        let start =
            calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now)) ?? now
        let days = QuizScoring.days(from: history)
        summary = QuizSummary(
            streak: QuizScoring.streak(days, today: now, calendar: calendar),
            recentDays: days.filter { $0.day >= start },
            ratingPoints: QuizRecords.ratingPoints(history, from: start), quizDays: days.count)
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

/// One topic's rating at the end of one day, for the charts.
struct RatingPoint: Identifiable, Equatable {
    let day: Date
    let topic: QuizTopic
    let rating: Double
    var id: String { "\(topic.rawValue)-\(day.timeIntervalSince1970)" }
}
