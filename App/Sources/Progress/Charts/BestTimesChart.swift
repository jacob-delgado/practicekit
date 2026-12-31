import Charts
import Practice
import SwiftUI

/// When the person plays cleanest: each weekday and part of the day, darker
/// the cleaner its reps went for what was played (`BestTimes.grid`; one
/// hue, light to dark), with how many reps, and gray where there was no
/// practice, with the values listed for anyone who would rather read
/// them. Shown once there are `BestTimes.slotsToChart` slots with reps,
/// as "What we noticed" waits for: one rep and forty at 100% say very
/// different things, and three slots were a thin floor.
struct BestTimesChart: View {
    let slots: [ProgressModel.BestSlot]

    /// The weekdays by number (1 is Sunday), from the Mac's first day of
    /// the week, a column each: read each time, as every week is, so a
    /// first day changed while the app runs reorders them.
    private static var weekdays: [Int] { BestTimes.weekdays() }
    private static var days: [String] {
        weekdays.map { Calendar.current.shortWeekdaySymbols[$0 - 1] }
    }
    private static let parts = BestTimes.PartOfDay.allCases.map { name($0) }
    /// The app's chart series, light to full, never the accent, which the
    /// person picks: a graphite one ran gray to gray, the no-practice gray
    /// among them, and a yellow one's lightest step all but vanished on
    /// white. Full, it holds 3.5:1 on the page light (#0088FF on #FFFFFF)
    /// and 5.2:1 dark (#0091FF on #1E1E1E); the lightest step, #A6D6FF
    /// and #14476D, only 1.25:1 against the no-practice gray (#E8E8E9,
    /// #363637), as a scale's light end does, so it is told apart by its
    /// hue and by the count of reps on it, which no empty cell has, and
    /// each cell's share is in the values listed (the previews' renders).
    private static let ramp = Gradient(colors: [
        Color.chartSeries.opacity(0.35), Color.chartSeries,
    ])
    private static let noPractice = Color.gray.opacity(0.2)

    /// A weekday and part of the day with no reps.
    private struct EmptyCell: Identifiable {
        let weekday: Int
        let part: BestTimes.PartOfDay
        var id: String { "\(weekday) \(part)" }
    }

    var body: some View {
        ChartCard(title: "When you play cleanest", whatFillsIt: whatFillsIt) {
            // Cells placed by number, each row and column a unit: on a
            // category axis, Swift Charts keeps room in each row for its
            // name and draws the cell as a strip at the row's foot, where it
            // reads as the next row's.
            Chart {
                ForEach(slots) { Self.cell($0) }
                ForEach(Self.emptyCells(besides: slots)) { Self.cell($0) }
            }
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
            // The whole scale, not the span of these slots, so a color
            // means the same share whatever was played.
            .chartForegroundStyleScale(domain: 0...100, range: Self.ramp)
            .chartLegend(position: .bottom, alignment: .leading) { legend }
            .frame(height: 160)
        } values: {
            ForEach(slots.sorted { $0.share > $1.share }) { slot in
                LabeledContent(Self.name(of: slot.weekday, slot.part), value: Self.clean(slot))
            }
        }
    }

    /// What fills the grid, and how far there is to go, until there are
    /// enough slots to draw it.
    private var whatFillsIt: String? {
        let soFar = SoFar(slots.count, of: BestTimes.slotsToChart)
        guard !soFar.isEnough else { return nil }
        return
            "When your reps go cleanest shows here once you've practiced at \(soFar.needed) different times of the week, a day and a part of the day each: \(soFar.said("times"))."
    }

    /// The scale, what gray means, and that each rep is read against its
    /// piece.
    private var legend: some View {
        VStack(alignment: .leading, spacing: 4) {
            scale
            Text(
                "Each number is the reps played then. Colors allow for hard pieces: a song you often miss won't make its time look bad."
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption)
        // The text color itself: `.primary` here is the chart's blue.
        .foregroundStyle(Color.primary)
        .accessibilityElement(children: .combine)
    }

    /// From less clean to cleaner than usual: each cell is read against
    /// how clean its pieces usually go, so "0%–100% clean" said what the
    /// colors don't.
    private var scale: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                Text("Less clean than usual")
                LinearGradient(gradient: Self.ramp, startPoint: .leading, endPoint: .trailing)
                    .frame(width: 80, height: 8)
                    .clipShape(.capsule)
                    .accessibilityHidden(true)
                Text("Cleaner than usual")
            }
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2).fill(Self.noPractice)
                    .frame(width: 12, height: 12)
                    .accessibilityHidden(true)
                Text("No practice")
            }
        }
    }

    /// The slot's cell, colored by its share of clean reps, with how
    /// many reps there were.
    private static func cell(_ slot: ProgressModel.BestSlot) -> some ChartContent {
        rectangle(weekday: slot.weekday, part: slot.part)
            .foregroundStyle(by: .value("Clean", slot.share * 100))
            .accessibilityLabel(name(of: slot.weekday, slot.part))
            .accessibilityValue(clean(slot))
            .annotation(position: .overlay) {
                // On a material, so the number reads on any shade; the
                // cell's value says it to VoiceOver.
                Text("\(slot.reps)").font(.caption2).monospacedDigit()
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 4)
                    .background(.regularMaterial, in: .capsule)
                    .accessibilityHidden(true)
            }
    }

    /// A cell with no practice, in gray.
    private static func cell(_ empty: EmptyCell) -> some ChartContent {
        rectangle(weekday: empty.weekday, part: empty.part)
            .foregroundStyle(noPractice)
            .accessibilityLabel(name(of: empty.weekday, empty.part))
            .accessibilityValue("No practice")
    }

    /// A cell's rectangle: its column and row a unit each, a hairline of
    /// the surface around it.
    private static func rectangle(weekday: Int, part: BestTimes.PartOfDay) -> RectangleMark {
        let column = Double(weekdays.firstIndex(of: weekday) ?? weekday - 1)
        let row = Double(row(of: part))
        return RectangleMark(
            xStart: .value("Day", column + 0.01), xEnd: .value("Day", column + 0.99),
            yStart: .value("Time of day", row + 0.04), yEnd: .value("Time of day", row + 0.96)
        )
    }

    /// Every weekday and part of the day that `slots` leaves out.
    private static func emptyCells(besides slots: [ProgressModel.BestSlot]) -> [EmptyCell] {
        let played = Set(slots.map { "\($0.weekday) \($0.part)" })
        return weekdays.flatMap { weekday in
            BestTimes.PartOfDay.allCases.map { EmptyCell(weekday: weekday, part: $0) }
        }
        .filter { !played.contains($0.id) }
    }

    /// "Tuesday Evening".
    private static func name(of weekday: Int, _ part: BestTimes.PartOfDay) -> String {
        "\(Calendar.current.weekdaySymbols[weekday - 1]) \(name(part))"
    }

    /// "72% clean, from 14 reps".
    private static func clean(_ slot: ProgressModel.BestSlot) -> String {
        let reps = slot.reps == 1 ? "1 rep" : "\(slot.reps) reps"
        return "\(Int((slot.share * 100).rounded()))% clean, from \(reps)"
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
    BestTimesChart(slots: eveningsAndMorningsAllWeek())
        .frame(width: 812)
        .padding()
}

// The accent as light as the page: the cells are the chart series', so
// they read the same whichever accent the person picks.
#Preview("Evenings and mornings all week, yellow and graphite") {
    VStack(spacing: 16) {
        BestTimesChart(slots: eveningsAndMorningsAllWeek()).tint(.yellow)
        BestTimesChart(slots: eveningsAndMorningsAllWeek()).tint(.gray)
    }
    .frame(width: 812)
    .padding()
}

#Preview("Not enough yet") {
    BestTimesChart(slots: [
        ProgressModel.BestSlot(weekday: 2, part: .evening, share: 0.8, reps: 9),
        ProgressModel.BestSlot(weekday: 4, part: .evening, share: 0.6, reps: 14),
    ])
    .frame(width: 812)
    .padding()
}

/// A week of evenings and mornings for the previews: one morning of a
/// single rep, the rest a handful or more, and the scale's two ends, the
/// least clean beside a cell with no practice.
private func eveningsAndMorningsAllWeek() -> [ProgressModel.BestSlot] {
    let slots: [ProgressModel.BestSlot] = (1...7).flatMap { (weekday: Int) in
        let evening = ProgressModel.BestSlot(
            weekday: weekday, part: .evening, share: 0.5 + Double(weekday) * 0.06,
            reps: 12 + weekday * 3)
        let morning = ProgressModel.BestSlot(
            weekday: weekday, part: .morning, share: 0.3 + Double(weekday % 3) * 0.1,
            reps: weekday == 4 ? 1 : 6)
        return [evening, morning]
    }
    let ends = [
        ProgressModel.BestSlot(weekday: 2, part: .afternoon, share: 0, reps: 4),
        ProgressModel.BestSlot(weekday: 6, part: .lateNight, share: 1, reps: 8),
    ]
    return slots + ends
}
