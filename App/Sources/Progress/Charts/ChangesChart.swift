import Charts
import Practice
import SwiftUI

/// Chord changes per minute over time, one line per change (docs/design.md,
/// *Progress*): the best timed minute each day for the changes drilled
/// most, each change its own color and its own shape, so color is never
/// all that tells them apart.
struct ChangesChart: View {
    let days: [ProgressModel.ChangeDay]
    /// The range's days, along the bottom.
    let axis: DayAxis
    /// What it says with no minute in the range: `toStart`, or for
    /// someone who has practiced, that the range had none.
    var whenEmpty = Self.toStart

    /// What fills an empty chart.
    static let toStart =
        "Time a minute of chord changes in a session: your best minute each day shows here."

    var body: some View {
        ChartCard(title: "Chord changes per minute", whatFillsIt: days.isEmpty ? whenEmpty : nil) {
            Chart(days) { day in
                LineMark(x: .value("Day", day.day, unit: .day), y: .value("Changes", day.count))
                    .foregroundStyle(by: .value("Change", day.change))
                    .symbol(by: .value("Change", day.change))
                PointMark(x: .value("Day", day.day, unit: .day), y: .value("Changes", day.count))
                    .foregroundStyle(by: .value("Change", day.change))
                    .symbol(by: .value("Change", day.change))
                    .symbolSize(50)
            }
            .chartForegroundStyleScale(domain: changes, range: Self.colors)
            .chartSymbolScale(domain: changes, range: Self.shapes)
            .chartYAxisLabel("Changes a minute")
            .dayAxis(axis)
            .chartLegend(position: .bottom, alignment: .leading) { legend }
            .frame(height: 160)
        } values: {
            ForEach(days) { day in
                LabeledContent(
                    "\(day.change), \(day.day.formatted(.dateTime.weekday(.wide).month().day()))",
                    value: day.count == 1 ? "1 change" : "\(day.count) changes")
            }
        }
    }

    /// The changes charted, in the order they are drawn and named.
    private var changes: [String] {
        Array(Set(days.map(\.change))).sorted()
    }

    /// The model charts at most four changes, the most drilled; one
    /// color and one shape for each.
    private static let colors: [Color] = [.blue, .orange, .green, .purple]
    private static let shapes: [AnyChartSymbolShape] = [
        AnyChartSymbolShape(.circle), AnyChartSymbolShape(.square),
        AnyChartSymbolShape(.triangle), AnyChartSymbolShape(.diamond),
    ]
    /// The SF Symbol of each shape, for the legend.
    private static let legendSymbols = [
        "circle.fill", "square.fill", "triangle.fill", "diamond.fill",
    ]

    private var legend: some View {
        let named = Array(changes.prefix(Self.shapes.count).enumerated())
        return HStack(spacing: 16) {
            ForEach(named, id: \.element) { index, change in
                LegendEntry(
                    name: change, symbol: Self.legendSymbols[index], color: Self.colors[index])
            }
        }
        .font(.callout)
    }
}

#Preview("Three changes over two weeks") {
    let today = Calendar.current.startOfDay(for: .now)
    let changes = ["G to C", "C to D", "D to Em"]
    let days: [ProgressModel.ChangeDay] = changes.enumerated().flatMap { index, change in
        (0..<14).map { offset in
            ProgressModel.ChangeDay(
                change: change,
                day: Calendar.current.date(byAdding: .day, value: offset - 13, to: today) ?? today,
                count: 14 + index * 4 + offset)
        }
    }
    return ChangesChart(
        days: days, axis: DayAxis(lastDays: 30, dataDays: days.map(\.day), today: .now)
    )
    .frame(width: 812)
    .padding()
}

#Preview("One day") {
    let today = Calendar.current.startOfDay(for: .now)
    return ChangesChart(
        days: [ProgressModel.ChangeDay(change: "G to C", day: today, count: 18)],
        axis: DayAxis(lastDays: 7, dataDays: [today], today: .now)
    )
    .frame(width: 812)
    .padding()
}

#Preview("No changes yet") {
    ChangesChart(days: [], axis: DayAxis(lastDays: 30, dataDays: [], today: .now))
        .frame(width: 812)
        .padding()
}
