import Charts
import Practice
import SwiftUI

/// Minutes practiced each day against the minutes planned, with the
/// hovered day's numbers. The plan is a dash across the day's bar, named
/// in the legend: gray dots without one hid behind tall bars, and no
/// one could say what they were.
struct MinutesChart: View {
    let days: [ProgressModel.DayMinutes]
    /// The range's days, along the bottom.
    let axis: DayAxis
    /// What it says with no days to draw.
    var whenEmpty = Self.toStart
    @State private var hovered: Date?

    /// What fills it, for someone who has practiced none.
    static let toStart =
        "Finish a session: the minutes you practiced each day show here, against the minutes you planned."

    var body: some View {
        ChartCard(title: "Minutes a day", whatFillsIt: days.isEmpty ? whenEmpty : nil) {
            Chart {
                ForEach(days) { day in
                    BarMark(
                        x: .value("Day", day.day, unit: .day), y: .value("Minutes", day.practiced)
                    )
                    .foregroundStyle(by: .value("Kind", Self.practiced))
                    if day.planned > 0 {
                        // Drawn after the bar, so it shows across it.
                        RectangleMark(
                            x: .value("Day", day.day, unit: .day),
                            y: .value("Minutes", day.planned), width: .ratio(0.9), height: .fixed(3)
                        )
                        .foregroundStyle(by: .value("Kind", Self.planned))
                    }
                }
                if let day = days.first(where: { $0.day == hovered }) {
                    RuleMark(x: .value("Day", day.day, unit: .day))
                        .foregroundStyle(.secondary.opacity(0.5))
                        // A chart mark keeps its label but not a value
                        .accessibilityLabel("Pointed at \(Self.describe(day))")
                        .annotation(
                            position: .top, overflowResolution: .init(x: .fit, y: .disabled)
                        ) {
                            HoverNote(text: Self.describe(day))
                        }
                }
            }
            .chartForegroundStyleScale([
                Self.practiced: Color.accentColor, Self.planned: Color.primary,
            ])
            .chartLegend(position: .bottom, alignment: .leading) { legend }
            .chartYAxisLabel("Minutes")
            .dayAxis(axis)
            .dayHover(days.map(\.day), selected: $hovered)
        } values: {
            ForEach(days) { day in
                LabeledContent(day.day.formatted(.dateTime.month().day()), value: Self.minutes(day))
            }
        }
    }

    private static let practiced = "Practiced"
    private static let planned = "Planned"

    private var legend: some View {
        HStack(spacing: 16) {
            LegendEntry(name: Self.practiced, symbol: "square.fill", color: .accentColor)
            LegendEntry(name: Self.planned, symbol: "minus", color: .primary)
        }
        .font(.callout)
    }

    /// "Dec 3: 12 of 15 min planned".
    static func describe(_ day: ProgressModel.DayMinutes) -> String {
        "\(day.day.formatted(.dateTime.month().day())): \(minutes(day))"
    }

    /// "12 of 15 min planned", or "12 min, none planned" on a day of
    /// playing counted as practice.
    private static func minutes(_ day: ProgressModel.DayMinutes) -> String {
        let practiced = Int(day.practiced.rounded())
        guard day.planned > 0 else { return "\(practiced) min, none planned" }
        return "\(practiced) of \(Int(day.planned)) min planned"
    }
}

#Preview("Two weeks of practice") {
    let today = Calendar.current.startOfDay(for: .now)
    let days = (0..<14).map { offset in
        ProgressModel.DayMinutes(
            day: Calendar.current.date(byAdding: .day, value: offset - 13, to: today) ?? today,
            practiced: Double(10 + offset % 5 * 5), planned: 25)
    }
    return MinutesChart(
        days: days, axis: DayAxis(lastDays: 30, dataDays: days.map(\.day), today: .now)
    )
    .frame(width: 812)
    .padding()
}

#Preview("One day") {
    let today = Calendar.current.startOfDay(for: .now)
    let days = [ProgressModel.DayMinutes(day: today, practiced: 12, planned: 15)]
    return MinutesChart(
        days: days, axis: DayAxis(lastDays: 30, dataDays: [today], today: .now)
    )
    .frame(width: 812)
    .padding()
}

#Preview("No practice yet") {
    MinutesChart(days: [], axis: DayAxis(lastDays: 30, dataDays: [], today: .now))
        .frame(width: 812)
        .padding()
}
