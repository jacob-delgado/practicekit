import Foundation
import Quiz

/// What the results and charts show, all derived from the answers.
extension QuizModel {
    /// Right answers today, out of 10.
    var score: Int { asked.filter { $0.outcome == .right }.count }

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

    /// Days in a row the quiz was taken.
    func streak(now: Date = .now) -> QuizScoring.Streak {
        QuizScoring.streak(QuizScoring.days(from: history), today: now, calendar: calendar)
    }

    /// Each quiz day's score, points and time over the last 30 days.
    func recentDays(now: Date = .now) -> [QuizScoring.Day] {
        let start = thirtyDaysBefore(now)
        return QuizScoring.days(from: history).filter { $0.day >= start }
    }

    /// Each topic's rating at the end of each quiz day of the last 30.
    func ratingDays(now: Date = .now) -> [RatingPoint] {
        QuizRecords.ratingPoints(history, from: thirtyDaysBefore(now))
    }

    /// How far today's quiz moved `topic`'s rating.
    func change(in topic: QuizTopic) -> Int {
        let now = standings[topic]?.rating ?? 800
        let before = startingStandings[topic]?.rating ?? 800
        return Int((now - before).rounded())
    }

    private func thirtyDaysBefore(_ now: Date) -> Date {
        calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now)) ?? now
    }
}

/// One topic's rating at the end of one day, for the charts.
struct RatingPoint: Identifiable, Equatable {
    let day: Date
    let topic: QuizTopic
    let rating: Double
    var id: String { "\(topic.rawValue)-\(day.timeIntervalSince1970)" }
}
