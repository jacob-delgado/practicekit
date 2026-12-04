import Charts
import SwiftUI

/// Minutes practiced each day against the minutes planned, with the
/// hovered day's numbers.
struct MinutesChart: View {
    let days: [ProgressModel.DayMinutes]
    @State private var hovered: Date?

    var body: some View {
        ChartCard(title: "Minutes a day", isEmpty: days.isEmpty) {
            Chart {
                ForEach(days) { day in
                    BarMark(
                        x: .value("Day", day.day, unit: .day), y: .value("Practiced", day.practiced)
                    )
                    PointMark(
                        x: .value("Day", day.day, unit: .day), y: .value("Planned", day.planned)
                    )
                    .symbol(.circle)
                    .foregroundStyle(.secondary)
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
            .dayHover(days.map(\.day), selected: $hovered)
        } values: {
            ForEach(days) { day in
                LabeledContent(day.day.formatted(.dateTime.month().day()), value: Self.minutes(day))
            }
        }
    }

    /// "Dec 3: 12 of 15 min planned".
    static func describe(_ day: ProgressModel.DayMinutes) -> String {
        "\(day.day.formatted(.dateTime.month().day())): \(minutes(day))"
    }

    private static func minutes(_ day: ProgressModel.DayMinutes) -> String {
        "\(Int(day.practiced.rounded())) of \(Int(day.planned)) min planned"
    }
}
