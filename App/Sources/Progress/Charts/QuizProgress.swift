import Practice
import PracticeVocabulary
import Quiz
import SwiftUI

/// Progress's Daily Quiz card: each topic's rating over the range, once
/// it holds two days of quizzes.
struct QuizProgress: View {
    let ratings: [RatingPoint]
    let standings: [QuizTopic: QuizStanding]
    /// Days with a quiz ever, in the range or not.
    let quizDays: Int
    /// The range's days, along each chart's bottom.
    let axis: DayAxis

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Daily Quiz ratings").font(.headline).accessibilityAddTraits(.isHeader)
            if let shortfall = QuizScoring.shortfall(
                daysShown: Set(ratings.map(\.day)).count, daysEver: quizDays)
            {
                Text(shortfall.sentence("in this range"))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                QuizRatingCharts(points: ratings, standings: standings, axis: axis)
            }
        }
    }
}

#Preview("Ten days of quizzes") {
    let today = Calendar.current.startOfDay(for: .now)
    let ratings: [RatingPoint] = QuizTopic.allCases.enumerated().flatMap { index, topic in
        (0..<10).map { offset in
            RatingPoint(
                day: Calendar.current.date(byAdding: .day, value: offset - 9, to: today) ?? today,
                topic: topic, rating: 820 + Double(index * 70 + offset * (6 + index * 3)))
        }
    }
    let standings = Dictionary(
        uniqueKeysWithValues: ratings.filter { $0.day == today }.map { point in
            (
                point.topic,
                QuizStanding(
                    rating: point.rating, answered: 40, best: QuizStanding.band(point.rating))
            )
        })
    return QuizProgress(
        ratings: ratings, standings: standings, quizDays: 10,
        axis: DayAxis(lastDays: 30, dataDays: [], today: .now)
    )
    .frame(width: 812)
    .padding()
}

#Preview("One day of quizzes") {
    let today = Calendar.current.startOfDay(for: .now)
    let ratings = QuizTopic.allCases.map { RatingPoint(day: today, topic: $0, rating: 824) }
    return QuizProgress(
        ratings: ratings, standings: [:], quizDays: 1,
        axis: DayAxis(lastDays: 30, dataDays: [], today: .now)
    )
    .frame(width: 812)
    .padding()
}

#Preview("Months of quizzes, one in this range") {
    let today = Calendar.current.startOfDay(for: .now)
    let ratings = QuizTopic.allCases.map { RatingPoint(day: today, topic: $0, rating: 1_040) }
    return QuizProgress(
        ratings: ratings, standings: [:], quizDays: 60,
        axis: DayAxis(lastDays: 30, dataDays: [], today: .now)
    )
    .frame(width: 812)
    .padding()
}

#Preview("No quizzes yet") {
    QuizProgress(
        ratings: [], standings: [:], quizDays: 0,
        axis: DayAxis(lastDays: 30, dataDays: [], today: .now)
    )
    .frame(width: 812)
    .padding()
}
