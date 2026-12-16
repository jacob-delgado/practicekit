import Foundation
import Journal
import PracticeVocabulary
import Quiz

/// The journal's quiz answers as the quiz's records.
enum QuizRecords {
    /// Every answer `person` has given, in the order asked.
    @MainActor
    static func all(in journal: Journal, for person: Person) throws -> [QuizAnswerRecord] {
        let all = DateInterval(start: .distantPast, end: .distantFuture)
        return try journal.quizAnswers(for: person, in: all).compactMap { answer in
            guard let topic = QuizTopic(rawValue: answer.topic),
                let rank = QuizRank(rawValue: answer.rank),
                let outcome = QuizOutcome(rawValue: answer.outcome)
            else { return nil }
            return QuizAnswerRecord(
                day: answer.day, order: answer.order, questionID: answer.questionID, topic: topic,
                rank: rank, outcome: outcome, seconds: answer.seconds)
        }
    }

    /// Each topic's rating at the end of each quiz day on or after `start`.
    static func ratingPoints(_ records: [QuizAnswerRecord], from start: Date) -> [RatingPoint] {
        QuizRating.history(from: records).filter { $0.day >= start }.flatMap { day in
            QuizTopic.allCases.map { topic in
                RatingPoint(day: day.day, topic: topic, rating: day.ratings[topic] ?? 800)
            }
        }
    }
}
