import Charts
import Practice
import SwiftUI

/// Minutes practiced each day against the minutes planned, with the
/// hovered day's numbers. The plan is a dash across the day's bar, named
/// in the legend: gray dots without one hid behind tall bars, and no
/// one could say what they were. A bar is the app's green for practice,
/// never the accent, which the person picks: yellow bars all but
/// vanished on the card.
struct MinutesChart: View {
    let days: [ProgressModel.DayMinutes]
    /// The range's days, along the bottom.
    let axis: DayAxis
    /// What it says with no days to draw.
    let whenEmpty: String
    @State private var hovered: Date?

    /// The minutes of `days` along `axis`, saying `whenEmpty` with none;
    /// `pointedAt`, a day already pointed at, as a preview shows its note.
    init(
        days: [ProgressModel.DayMinutes], axis: DayAxis, whenEmpty: String = Self.toStart,
        pointedAt: Date? = nil
    ) {
        self.days = days
        self.axis = axis
        self.whenEmpty = whenEmpty
        _hovered = State(initialValue: pointedAt)
    }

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
                        // Drawn after the bar, so it shows across it, on a
                        // point of the page's ground either side: on the
                        // green bar the dash, in the label color, is 1.5:1
                        // dark; on its ground it is 10.8:1 dark and 14.4:1
                        // light, and the ground 7.1:1 and 4.3:1 on the bar.
                        RectangleMark(
                            x: .value("Day", day.day, unit: .day),
                            y: .value("Minutes", day.planned), width: .ratio(0.9), height: .fixed(5)
                        )
                        .foregroundStyle(.background)
                        .accessibilityHidden(true)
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
                        // Fitted inside the plot: above it, at the right
                        // edge, the note sat on the axis's name. The axis
                        // leaves it room above the bars (MinutesAxis).
                        .annotation(
                            position: .top,
                            overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
                        ) {
                            HoverNote(text: Self.describe(day))
                        }
                }
            }
            .chartForegroundStyleScale([
                Self.practiced: Color.success, Self.planned: Color.primary,
            ])
            .chartLegend(position: .bottom, alignment: .leading) { legend }
            .chartYScale(domain: 0...minutesAxis.top)
            .chartYAxis { AxisMarks(values: .stride(by: Double(minutesAxis.step))) }
            .chartYAxisLabel("Minutes")
            .dayAxis(axis)
            .dayHover(days.map(\.day), selected: $hovered)
        } values: {
            ForEach(days) { day in
                LabeledContent(day.day.formatted(.dateTime.month().day()), value: Self.minutes(day))
            }
        }
    }

    /// Room above the tallest bar or plan for a pointed-at day's note.
    private var minutesAxis: MinutesAxis {
        MinutesAxis(highest: days.map { max($0.practiced, $0.planned) }.max() ?? 0)
    }

    private static let practiced = "Practiced"
    private static let planned = "Planned"

    private var legend: some View {
        HStack(spacing: 16) {
            LegendEntry(name: Self.practiced, symbol: "square.fill", color: .success)
            LegendEntry(name: Self.planned, symbol: "minus", color: .primary)
        }
        .font(.callout)
    }

    /// "Dec 3: 12 of 15 min planned".
    static func describe(_ day: ProgressModel.DayMinutes) -> String {
        "\(day.day.formatted(.dateTime.month().day())): \(minutes(day))"
    }

    /// "12 of 15 min planned", "40 min, 25 planned" past the plan, or "12
    /// min, none planned" on a day of playing counted as practice.
    private static func minutes(_ day: ProgressModel.DayMinutes) -> String {
        MinutesAgainstPlan.words(
            practiced: Int(day.practiced.rounded()), planned: Int(day.planned))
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

/// A month of practice whose first and last days are its longest, so a
/// note pointing at either sits at the plot's top corner.
@MainActor
private func monthOfPractice(pointedAt: (_ first: Date, _ last: Date) -> Date) -> some View {
    let today = Calendar.current.startOfDay(for: .now)
    let days = (0..<30).map { offset in
        ProgressModel.DayMinutes(
            day: Calendar.current.date(byAdding: .day, value: offset - 29, to: today) ?? today,
            practiced: offset == 0 || offset == 29 ? 40 : Double(10 + offset % 5 * 5),
            planned: 25)
    }
    return MinutesChart(
        days: days, axis: DayAxis(lastDays: 30, dataDays: days.map(\.day), today: .now),
        pointedAt: pointedAt(days[0].day, days[29].day)
    )
    .frame(width: 812)
    .padding()
}

#Preview("Pointed at the first day, the longest") {
    monthOfPractice { first, _ in first }
}

#Preview("Pointed at today, the longest") {
    monthOfPractice { _, last in last }
}

#Preview("No practice yet") {
    MinutesChart(days: [], axis: DayAxis(lastDays: 30, dataDays: [], today: .now))
        .frame(width: 812)
        .padding()
}
