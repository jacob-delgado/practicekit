import Quiz
import SwiftUI

/// The quiz streak under today's results, once counted, a moment after
/// the results show, as the days before the 30 are read apart: never a
/// streak of 0 days. Until then its line keeps its place, unseen, so
/// what is below it never moves as it comes. A read that failed is said,
/// behind an information sign.
struct QuizStreakLine: View {
    let streak: QuizStreakCount.Shown

    var body: some View {
        switch streak {
        case .counting:
            Self.counted(QuizScoring.Streak(current: 0, longest: 0, perfect: 0))
                .hidden()
                .accessibilityHidden(true)
        case .counted(let streak):
            Self.counted(streak)
        case .unavailable:
            TintedIconLabel.notice("Your quiz streak couldn't be read.")
        }
    }

    private static func counted(_ streak: QuizScoring.Streak) -> some View {
        HStack(spacing: 16) {
            // Not "in a row": as practice's, a quiz streak survives one
            // day off a week (QuizScoring.streak).
            Label("Quiz streak: ^[\(streak.current) day](inflect: true)", systemImage: "flame")
            Text("Longest: ^[\(streak.longest) day](inflect: true)")
            if streak.perfect > 0 {
                Label(
                    streak.perfect == 1 ? "1 perfect 10" : "\(streak.perfect) perfect 10s",
                    systemImage: "star")
            }
        }
    }
}

#Preview("The streak, counted") {
    QuizStreakLine(streak: .counted(QuizScoring.Streak(current: 12, longest: 30, perfect: 2)))
        .padding()
}

#Preview("The streak couldn't be read") {
    QuizStreakLine(streak: .unavailable).padding()
}

#Preview("The streak being counted, its place kept") {
    VStack(alignment: .leading, spacing: 12) {
        Text("Above it")
        QuizStreakLine(streak: .counting)
        Text("Below it, where it will stay")
    }
    .padding()
}
