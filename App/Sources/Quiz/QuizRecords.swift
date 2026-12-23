import Foundation
import Journal
import PracticeVocabulary
import Quiz

/// The journal's quiz answers as the quiz's records, what the planner
/// remembers of them, and the ratings the charts draw.
enum QuizRecords {
    /// The answers `person` gave on the days that begin in `interval`, in
    /// the order asked.
    @MainActor
    static func answers(
        in journal: Journal, for person: Person, during interval: DateInterval
    ) throws -> [QuizAnswerRecord] {
        let calendar = Calendar.current
        let answers = try journal.quizAnswers(for: person, in: interval, calendar: calendar)
        return answers.compactMap { kept in
            let answer = kept.answer
            guard let topic = QuizTopic(rawValue: answer.topic),
                let rank = QuizRank(rawValue: answer.rank)
            else { return nil }
            return QuizAnswerRecord(
                day: kept.day.start(in: calendar), order: answer.order,
                questionID: answer.questionID, topic: topic, rank: rank, outcome: answer.outcome,
                seconds: answer.seconds)
        }
    }

    /// What the planner remembers of every answer `person` has given, as
    /// the journal keeps it: a row a question and the newest days'
    /// answers, never every answer.
    @MainActor
    static func memory(in journal: Journal, for person: Person) throws -> QuizMemory {
        let calendar = Calendar.current
        let recall = try journal.quizRecall(of: person)
        return QuizMemory(
            seen: recall.latest.mapValues {
                QuizMemory.Seen(day: $0.day.start(in: calendar), outcome: $0.outcome)
            },
            misses: recall.misses, lastTen: recall.lastTen)
    }

    /// Each topic's rating at the end of each quiz day of `standings`,
    /// oldest first, each day at its start in `calendar`.
    static func ratingPoints(
        _ standings: [DayNumber: [QuizTopic: QuizStanding]], calendar: Calendar
    ) -> [RatingPoint] {
        standings.sorted { $0.key < $1.key }.flatMap { day, standings in
            QuizTopic.allCases.map { topic in
                RatingPoint(
                    day: day.start(in: calendar), topic: topic,
                    rating: (standings[topic] ?? .start).rating)
            }
        }
    }
}
