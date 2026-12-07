import Quiz
import SwiftUI

/// Progress's Daily Quiz card: each topic's rating over the range.
struct QuizProgress: View {
    let ratings: [RatingPoint]
    let standings: [QuizTopic: QuizStanding]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Daily Quiz ratings").font(.headline)
            if ratings.isEmpty {
                Text("Nothing to show yet.").foregroundStyle(.secondary)
            } else {
                QuizRatingCharts(points: ratings, standings: standings)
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
    return QuizProgress(ratings: ratings, standings: standings)
        .frame(width: 812)
        .padding()
}

#Preview("No quizzes yet") {
    QuizProgress(ratings: [], standings: [:])
        .frame(width: 812)
        .padding()
}
