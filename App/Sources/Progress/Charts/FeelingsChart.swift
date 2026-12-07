import Charts
import Journal
import SwiftUI

/// How sessions felt, week by week: the bad, OK and good ones stacked, in
/// the session faces' colors, with the counts listed for anyone who would
/// rather read them.
struct FeelingsChart: View {
    let weeks: [ProgressModel.WeekFeeling]

    var body: some View {
        ChartCard(title: "How sessions felt", isEmpty: weeks.isEmpty) {
            Chart(weeks) { week in
                // Weeks as names, so the chart and VoiceOver say "Week of
                // November 29", not a span of dates.
                BarMark(
                    x: .value("Week", Self.weekName(week.week)),
                    y: .value("Sessions", week.sessions)
                )
                .foregroundStyle(by: .value("Feeling", Self.name(week.feeling)))
            }
            .chartForegroundStyleScale([
                Self.name(.sad): Color("FeelingSad"), Self.name(.okay): Color("FeelingOK"),
                Self.name(.happy): Color("FeelingHappy"),
            ])
            .chartLegend(position: .bottom, alignment: .leading)
            .frame(height: 160)
        } values: {
            ForEach(weeks) { week in
                LabeledContent(
                    "\(Self.weekName(week.week)), \(Self.name(week.feeling))",
                    value: week.sessions == 1 ? "1 session" : "\(week.sessions) sessions")
            }
        }
    }

    private static func weekName(_ start: Date) -> String {
        "Week of \(start.formatted(.dateTime.month(.wide).day()))"
    }

    private static func name(_ feeling: PracticeSession.Feeling) -> String {
        switch feeling {
        case .sad: "Hard"
        case .okay: "OK"
        case .happy: "Good"
        }
    }
}

#Preview("Four weeks of sessions") {
    let thisWeek = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
    let weeks: [ProgressModel.WeekFeeling] = (0..<4).flatMap { index in
        let week =
            Calendar.current.date(byAdding: .weekOfYear, value: index - 3, to: thisWeek) ?? thisWeek
        return [
            ProgressModel.WeekFeeling(week: week, feeling: .sad, sessions: 3 - index % 3),
            ProgressModel.WeekFeeling(week: week, feeling: .okay, sessions: 2),
            ProgressModel.WeekFeeling(week: week, feeling: .happy, sessions: 1 + index),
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
