import Charts
import Practice
import PracticeVocabulary
import Quiz
import SwiftUI

/// After today's quiz: the score, points, time and streak, every question
/// with its answer and why, then each topic's rating and today's change
/// and the last 30 days. The questions come before the charts: they are
/// what a learner acts on.
struct QuizResults: View {
    let model: QuizModel
    let result: QuizResult

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Summary(model: model, result: result)
            QuestionList(asked: result.asked)
            VStack(alignment: .leading, spacing: 8) {
                Text("Your rating in each topic").font(.title3.weight(.semibold))
                Text("It rises with right answers, more for hard ones, and falls with misses.")
                if let shortfall = QuizScoring.shortfall(
                    daysShown: Set(model.summary.ratingPoints.map(\.day)).count,
                    daysEver: model.summary.quizDays)
                {
                    Text(shortfall.sentence("in the last 30 days"))
                        .fixedSize(horizontal: false, vertical: true)
                }
                // The last 30 days, today among them, as the summary reads
                // them.
                QuizRatingCharts(
                    points: model.summary.ratingPoints, standings: model.standings,
                    axis: DayAxis(lastDays: 30, dataDays: [], today: .now),
                    changes: Dictionary(
                        uniqueKeysWithValues: QuizTopic.allCases.map { ($0, model.change(in: $0)) })
                )
            }
            LastThirtyDays(days: model.summary.recentDays, daysEver: model.summary.quizDays)
        }
    }
}

private struct Summary: View {
    let model: QuizModel
    let result: QuizResult
    @State private var showsPointsRule = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(
                Self.headline(answered: result.answered, right: result.score)
            )
            .font(.system(size: 40, weight: .bold, design: .rounded))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            if result.unanswered > 0 {
                Text(Self.unansweredLine(result.unanswered))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("\(result.points) points in \(Self.duration(result.seconds))")
                .font(.title3)
            // Read every day of the first week, then folded away, where
            // repeated daily it was noise.
            if model.summary.quizDays > Self.daysPointsAreExplained {
                Disclosure("How points work", isExpanded: $showsPointsRule) {
                    pointsRule.padding(.top, 4)
                }
            } else {
                pointsRule
            }
            streakLine
            Text("Come back tomorrow for the next one.")
        }
    }

    /// The streak once counted, a moment after the results show, as the
    /// days before the 30 are read apart: nothing till then, never a
    /// streak of 0 days.
    @ViewBuilder private var streakLine: some View {
        switch model.summary.streak {
        case .counting:
            EmptyView()
        case .counted(let streak):
            HStack(spacing: 16) {
                // Not "in a row": as practice's, a quiz streak survives
                // one day off a week (QuizScoring.streak).
                Label("Quiz streak: ^[\(streak.current) day](inflect: true)", systemImage: "flame")
                Text("Longest: ^[\(streak.longest) day](inflect: true)")
                if streak.perfect > 0 {
                    Label(
                        streak.perfect == 1 ? "1 perfect 10" : "\(streak.perfect) perfect 10s",
                        systemImage: "star")
                }
            }
        case .unavailable:
            Label("Your quiz streak couldn't be read.", systemImage: "flame")
        }
    }

    /// The score out of 10, or, for a quiz left early, how far it got:
    /// "1 of 10 right" in large type read as failing a quiz barely begun.
    static func headline(answered: Int, right: Int) -> String {
        guard answered < QuizPlanner.length else { return "\(right) of \(answered) right" }
        guard answered > 0 else { return "Stopped before the first answer" }
        let questions = answered == 1 ? "1 question" : "\(answered) questions"
        return "Stopped after \(questions): \(right) right"
    }

    /// What became of the questions left when the quiz ended early.
    static func unansweredLine(_ count: Int) -> String {
        count == 1
            ? "The question you didn't answer counts as missed in today's score, but doesn't change your rating."
            : "The \(count) questions you didn't answer count as missed in today's score, but don't change your rating."
    }

    static func duration(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded()).formatted(
            .units(allowed: [.minutes, .seconds], width: .wide))
    }

    /// The quiz days the points rule shows open, before it folds away.
    private static let daysPointsAreExplained = 7

    private var pointsRule: some View {
        Text(
            "A right answer earns 10 points at Beginner up to 50 at Expert, and 50% more within 10 seconds, 25% more within 20. For a question you hear, the seconds count from the last time you play its sound. Speed adds bonus points but never lowers your rating."
        )
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Score, points and time for each of the last 30 days, once there are
/// two days to set side by side.
private struct LastThirtyDays: View {
    let days: [QuizScoring.Day]
    /// Days with a quiz ever, to tell a first quiz from a quiet month.
    let daysEver: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Last 30 days").font(.title3.weight(.semibold))
            if let shortfall = QuizScoring.shortfall(daysShown: days.count, daysEver: daysEver) {
                Text(shortfall.sentence("in the last 30 days"))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                score
                points
                time
            }
        }
    }

    /// Right answers out of 10 a day; a day left early is marked Stopped
    /// rather than drawn as a low score, which it isn't.
    private var score: some View {
        ChartCard(title: "Score") {
            Chart(days, id: \.day) { day in
                if day.wasStopped {
                    RuleMark(x: .value("Day", day.day, unit: .day), yStart: 0, yEnd: 10)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .foregroundStyle(.secondary)
                        .annotation(position: .top) { Text("Stopped").font(.caption) }
                } else {
                    BarMark(x: .value("Day", day.day, unit: .day), y: .value("Score", day.score))
                }
            }
            .chartYScale(domain: 0...10)
        } values: {
            ForEach(days, id: \.day) { day in
                Text("\(day.day.formatted(date: .abbreviated, time: .omitted)): \(scoreLine(day))")
            }
        }
    }

    private func scoreLine(_ day: QuizScoring.Day) -> String {
        guard day.wasStopped else { return "\(day.score) right" }
        let questions = day.answered == 1 ? "1 question" : "\(day.answered) questions"
        return "stopped after \(questions), \(day.score) right"
    }

    private var time: some View {
        ChartCard(title: "Time") {
            Chart(days, id: \.day) { day in
                BarMark(
                    x: .value("Day", day.day, unit: .day),
                    y: .value("Minutes", day.seconds / 60))
            }
            .chartYAxisLabel("Minutes")
        } values: {
            ForEach(days, id: \.day) { day in
                Text(
                    "\(day.day.formatted(date: .abbreviated, time: .omitted)): \(Summary.duration(day.seconds))"
                )
            }
        }
    }

    /// Points a day, bonus included.
    private var points: some View {
        ChartCard(title: "Points") {
            Chart(days, id: \.day) { day in
                BarMark(x: .value("Day", day.day, unit: .day), y: .value("Points", day.points))
            }
            .chartYScale(domain: 0...Double(max(days.map(\.points).max() ?? 1, 1)))
        } values: {
            ForEach(days, id: \.day) { day in
                Text(
                    "\(day.day.formatted(date: .abbreviated, time: .omitted)): \(day.points) points"
                )
            }
        }
    }
}

/// Every question today: the right answer, yours, and why.
private struct QuestionList: View {
    let asked: [QuizRun.Asked]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Today's questions").font(.title3.weight(.semibold))
            ForEach(asked) { question in
                VStack(alignment: .leading, spacing: 4) {
                    // Above the question, as the question showed it, and
                    // apart from its element: the audit measures an
                    // element's whole frame, and the badge's fill there
                    // outweighed a short answer's text. The element says
                    // it first instead, so it is one stop, not a second
                    // one heard as the next question's.
                    rankAndTopic(question).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Image(
                                systemName: question.outcome == .right
                                    ? "checkmark.circle.fill" : "xmark.circle.fill"
                            )
                            .foregroundStyle(question.outcome == .right ? .success : .red)
                            Text(question.item.question.prompt).fontWeight(.semibold)
                        }
                        Text(answerLine(question))
                        Text(question.item.question.explanation).font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(question))
                    .accessibilityAddTraits(.isStaticText)
                }
            }
        }
    }

    private func rankAndTopic(_ question: QuizRun.Asked) -> some View {
        HStack(spacing: 8) {
            RankBadge(rank: question.item.question.rank, holder: .question)
            Text(question.item.question.topic.title).font(.caption)
        }
    }

    /// The question as VoiceOver says it, in one: its rank and topic, then
    /// what the row shows.
    private func spoken(_ question: QuizRun.Asked) -> String {
        let shown = question.item.question
        return [
            "\(shown.rank.title) question, \(shown.topic.title)", shown.prompt,
            answerLine(question), shown.explanation,
        ]
        .map { $0.last.map { ".?!".contains($0) } == true ? $0 : $0 + "." }
        .joined(separator: " ")
    }

    private func answerLine(_ question: QuizRun.Asked) -> String {
        let right = question.item.question.answer
        switch question.outcome {
        case .right: return "Right: \(right)"
        case .wrong:
            let yours = question.choice.map { question.item.choices[$0] } ?? ""
            return "You said \(yours); it's \(right)"
        default: return "Not reached; it's \(right)"
        }
    }
}

/// Today's results after `pastDays` days of quizzes, today's taken by
/// `take`.
@MainActor
private func resultsPreview(pastDays: Int = 0, _ take: (QuizModel) -> Void) -> some View {
    let quiz = QuizModel.preview(pastDays: pastDays)
    quiz.model.start()
    take(quiz.model)
    return ScrollView {
        if let result = quiz.model.result {
            QuizResults(model: quiz.model, result: result).frame(width: 712).padding()
        }
    }
    .frame(height: 760)
}

#Preview("Today's results, two weeks in") {
    resultsPreview(pastDays: 14) { $0.previewFinish() }
}

#Preview("A first quiz's results") {
    resultsPreview { $0.previewFinish() }
}

#Preview("Left after one question") {
    resultsPreview(pastDays: 3) { model in
        model.previewAnswerRight()
        model.leave()
    }
}
