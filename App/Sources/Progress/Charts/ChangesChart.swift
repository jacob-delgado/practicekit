import Charts
import SwiftUI

/// Chord changes per minute over time, one line per change (docs/design.md,
/// *Progress*): the best timed minute each day for the changes drilled
/// most.
struct ChangesChart: View {
    let days: [ProgressModel.ChangeDay]

    var body: some View {
        ChartCard(
            title: "Chord changes per minute",
            whatFillsIt: days.isEmpty
                ? "Time a minute of chord changes in a session: your best minute each day shows here."
                : nil
        ) {
            Chart(days) { day in
                LineMark(x: .value("Day", day.day, unit: .day), y: .value("Changes", day.count))
                    .foregroundStyle(by: .value("Change", day.change))
                PointMark(x: .value("Day", day.day, unit: .day), y: .value("Changes", day.count))
                    .foregroundStyle(by: .value("Change", day.change))
            }
            .chartYAxisLabel("Changes a minute")
            .chartLegend(position: .bottom, alignment: .leading)
            .frame(height: 160)
        } values: {
            ForEach(days) { day in
                LabeledContent(
                    "\(day.change), \(day.day.formatted(.dateTime.weekday(.wide).month().day()))",
                    value: day.count == 1 ? "1 change" : "\(day.count) changes")
            }
        }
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
    return ChangesChart(days: days)
        .frame(width: 812)
        .padding()
}

#Preview("No changes yet") {
    ChangesChart(days: [])
        .frame(width: 812)
        .padding()
}
