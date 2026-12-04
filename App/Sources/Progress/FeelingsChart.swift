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
