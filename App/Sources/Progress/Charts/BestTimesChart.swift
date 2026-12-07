import Charts
import Practice
import SwiftUI

/// When the person plays cleanest: each weekday and part of the day, darker
/// for a larger share of clean reps (one hue, light to dark), with the
/// values listed for anyone who would rather read them. Shown once there are
/// three slots with reps, as "What we noticed" waits for.
struct BestTimesChart: View {
    let slots: [ProgressModel.BestSlot]

    private static let days = Calendar.current.shortWeekdaySymbols
    private static let parts = BestTimes.PartOfDay.allCases.map { name($0) }

    var body: some View {
        ChartCard(title: "When you play cleanest", isEmpty: slots.count < 3) {
            // Cells placed by number, each row and column a unit: on a
            // category axis, Swift Charts keeps room in each row for its
            // name and draws the cell as a strip at the row's foot, where it
            // reads as the next row's.
            Chart(slots) { Self.cell($0) }
                .chartXScale(domain: 0...Self.days.count)
                .chartYScale(domain: 0...Self.parts.count)
                // A line at each edge of a column or row, and each name
                // between its two: a day's centered on its column, a part
                // of the day's at its row's middle, where `centered` has no
                // effect.
                .chartXAxis {
                    AxisMarks(values: Array(0...Self.days.count)) { value in
                        AxisGridLine()
                        AxisValueLabel(centered: true) { Text(Self.label(value, in: Self.days)) }
                    }
                }
                .chartYAxis {
                    AxisMarks(values: Array(0...Self.parts.count)) { _ in AxisGridLine() }
                    AxisMarks(
                        position: .leading, values: Self.parts.indices.map { Double($0) + 0.5 }
                    ) { value in
                        AxisValueLabel { Text(Self.label(value, in: Self.parts.reversed())) }
                    }
                }
                .chartForegroundStyleScale(
                    range: Gradient(colors: [Color.accentColor.opacity(0.15), Color.accentColor])
                )
                .chartLegend(position: .bottom, alignment: .leading)
                .frame(height: 160)
        } values: {
            ForEach(slots.sorted { $0.share > $1.share }) { slot in
                LabeledContent(Self.name(of: slot), value: Self.clean(slot))
            }
        }
    }

    /// The slot's cell: its column and row a unit each, a hairline of the
    /// surface around it.
    private static func cell(_ slot: ProgressModel.BestSlot) -> some ChartContent {
        let column = Double(slot.weekday - 1)
        let row = Double(row(of: slot.part))
        return RectangleMark(
            xStart: .value("Day", column + 0.01), xEnd: .value("Day", column + 0.99),
            yStart: .value("Time of day", row + 0.04), yEnd: .value("Time of day", row + 0.96)
        )
        .foregroundStyle(by: .value("Clean", slot.share * 100))
        .accessibilityLabel(name(of: slot))
        .accessibilityValue(clean(slot))
    }

    /// "Tuesday Evening".
    private static func name(of slot: ProgressModel.BestSlot) -> String {
        "\(Calendar.current.weekdaySymbols[slot.weekday - 1]) \(name(slot.part))"
    }

    /// "72% clean".
    private static func clean(_ slot: ProgressModel.BestSlot) -> String {
        "\(Int((slot.share * 100).rounded()))% clean"
    }

    /// The row of `part` counted from the foot, so the morning is on top.
    private static func row(of part: BestTimes.PartOfDay) -> Int {
        let parts = BestTimes.PartOfDay.allCases
        return parts.count - 1 - (parts.firstIndex(of: part) ?? 0)
    }

    /// The name of the unit an axis mark at `value` starts or sits in: none
    /// for the mark that closes the last.
    private static func label(_ value: AxisValue, in names: [String]) -> String {
        guard let position = value.as(Double.self), names.indices.contains(Int(position)) else {
            return ""
        }
        return names[Int(position)]
    }

    private nonisolated static func name(_ part: BestTimes.PartOfDay) -> String {
        switch part {
        case .morning: "Morning"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        case .lateNight: "Late night"
        }
    }
}

#Preview("Evenings and mornings all week") {
    let slots: [ProgressModel.BestSlot] = (1...7).flatMap { weekday in
        [
            ProgressModel.BestSlot(
                weekday: weekday, part: .evening, share: 0.5 + Double(weekday) * 0.06),
            ProgressModel.BestSlot(
                weekday: weekday, part: .morning, share: 0.3 + Double(weekday % 3) * 0.1),
        ]
    }
    return BestTimesChart(slots: slots)
        .frame(width: 812)
        .padding()
}

#Preview("Not enough yet") {
    BestTimesChart(slots: [ProgressModel.BestSlot(weekday: 2, part: .evening, share: 0.8)])
        .frame(width: 812)
        .padding()
}
