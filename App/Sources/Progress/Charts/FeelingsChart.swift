import Charts
import Journal
import SwiftUI

/// How hard sessions felt, week by week: too hard, about right and too
/// easy stacked on one blue ramp, darker for harder, with the counts
/// listed for anyone who would rather read them.
struct FeelingsChart: View {
    let weeks: [ProgressModel.WeekFeeling]
    /// What it says with no weeks to draw.
    var whenEmpty = Self.toStart

    /// What fills it, for someone who has rated none.
    static let toStart =
        "Say how a session felt as you finish it: each week's sessions show here by how hard they felt."

    var body: some View {
        ChartCard(title: "How sessions felt", whatFillsIt: weeks.isEmpty ? whenEmpty : nil) {
            Chart(weeks) { week in
                // Weeks as names, so the chart and VoiceOver say "Week of
                // November 29", not a span of dates.
                BarMark(
                    x: .value("Week", Self.weekName(week.week)),
                    y: .value("Sessions", week.sessions)
                )
                .foregroundStyle(by: .value("Feeling", week.feeling.word))
            }
            .chartForegroundStyleScale([
                PracticeSession.Feeling.tooHard.word: Color("FeelingTooHard"),
                PracticeSession.Feeling.aboutRight.word: Color("FeelingAboutRight"),
                PracticeSession.Feeling.tooEasy.word: Color("FeelingTooEasy"),
            ])
            .chartLegend(position: .bottom, alignment: .leading)
            .frame(height: 160)
        } values: {
            ForEach(weeks) { week in
                LabeledContent(
                    "\(Self.weekName(week.week)), \(week.feeling.word)",
                    value: week.sessions == 1 ? "1 session" : "\(week.sessions) sessions")
            }
        }
    }

    private static func weekName(_ start: Date) -> String {
        "Week of \(start.formatted(.dateTime.month(.wide).day()))"
    }
}

#Preview("Four weeks of sessions") {
    let thisWeek = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
    let weeks: [ProgressModel.WeekFeeling] = (0..<4).flatMap { index in
        let week =
            Calendar.current.date(byAdding: .weekOfYear, value: index - 3, to: thisWeek) ?? thisWeek
        return [
            ProgressModel.WeekFeeling(week: week, feeling: .tooHard, sessions: 3 - index % 3),
            ProgressModel.WeekFeeling(week: week, feeling: .aboutRight, sessions: 2),
            ProgressModel.WeekFeeling(week: week, feeling: .tooEasy, sessions: 1 + index),
        ]
    }
    return FeelingsChart(weeks: weeks)
        .frame(width: 812)
        .padding()
}

#Preview("No sessions rated yet") {
    FeelingsChart(weeks: [])
        .frame(width: 812)
        .padding()
}
