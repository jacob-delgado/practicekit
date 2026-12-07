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
            Chart(slots) { slot in
                RectangleMark(
                    x: .value("Day", Self.days[slot.weekday - 1]),
                    y: .value("Time of day", Self.name(slot.part))
                )
                .foregroundStyle(by: .value("Clean", slot.share * 100))
            }
            .chartXScale(domain: Self.days)
            .chartYScale(domain: Self.parts)
            .chartForegroundStyleScale(
                range: Gradient(colors: [Color.accentColor.opacity(0.15), Color.accentColor])
            )
            .chartLegend(position: .bottom, alignment: .leading)
            .frame(height: 160)
        } values: {
            ForEach(slots.sorted { $0.share > $1.share }) { slot in
                LabeledContent(
                    "\(Calendar.current.weekdaySymbols[slot.weekday - 1]) \(Self.name(slot.part))",
                    value: "\(Int((slot.share * 100).rounded()))% clean")
            }
        }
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
