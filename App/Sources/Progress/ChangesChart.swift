import Charts
import SwiftUI

/// Chord changes per minute over time, one line per change (docs/design.md,
/// *Progress*): the best timed minute each day for the changes drilled
/// most.
struct ChangesChart: View {
    let days: [ProgressModel.ChangeDay]

    var body: some View {
        ChartCard(title: "Chord changes per minute", isEmpty: days.isEmpty) {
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
