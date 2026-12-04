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
