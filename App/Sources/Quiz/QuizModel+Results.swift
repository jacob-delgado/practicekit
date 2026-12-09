import Foundation
import Quiz

/// What the results and charts show, all derived from the answers.
extension QuizModel {
    /// Right answers today, out of 10.
    var score: Int { asked.filter { $0.outcome == .right }.count }

    /// Today's questions the quiz ended before they were answered: missed
    /// in the score, though they don't move the rating.
    var unanswered: Int { asked.filter { $0.outcome == .unanswered }.count }

    /// Today's points, bonus included.
    var points: Int {
        asked.reduce(0) {
            $0
                + QuizScoring.points(
                    rank: $1.item.question.rank, outcome: $1.outcome ?? .unanswered,
                    seconds: $1.seconds)
        }
    }

    /// Time spent answering today.
    var seconds: Double { asked.reduce(0) { $0 + $1.seconds } }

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

    /// How far today's quiz moved `topic`'s rating.
    func change(in topic: QuizTopic) -> Int {
        let now = standings[topic]?.rating ?? 800
        let before = startingStandings[topic]?.rating ?? 800
        return Int((now - before).rounded())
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
