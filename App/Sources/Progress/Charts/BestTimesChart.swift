import Charts
import Practice
import SwiftUI

/// When the person plays cleanest: each weekday and part of the day,
/// colored by how much cleaner or less clean than usual its reps went for
/// what was played (`BestTimes.grid`), blue above usual and red below,
/// pale at usual, a time with few reps dashed and drawn paler, with how
/// many reps, and the time that stands out on evidence
/// (`BestTimes.standsOut`) named above with a star on its cell. Usual
/// sits at the scale's middle, never at the person's overall share on a
/// 0–100 ramp, where a player clean 85% of the time saw every cell at the
/// "Cleaner than usual" end. The values list says what was counted, in
/// reps ("18 of 20 clean on 4 days, where what you played then usually
/// goes about 16 of 20"), for anyone who would rather read them. Shown
/// once there are `BestTimes.slotsToChart` slots with reps.
struct BestTimesChart: View {
    let slots: [ProgressModel.BestSlot]
    /// The range shown, whose days the answer names.
    var range: ProgressModel.Range = .all

    /// The weekdays by number (1 is Sunday), from the Mac's first day of
    /// the week, a column each: read each time, as every week is, so a
    /// first day changed while the app runs reorders them.
    private static var weekdays: [Int] { BestTimes.weekdays() }
    private static var days: [String] {
        weekdays.map { Calendar.current.shortWeekdaySymbols[$0 - 1] }
    }
    private static let parts = BestTimes.PartOfDay.allCases.map { name($0) }
    /// Points from usual either way that take a cell's color to its end:
    /// a time 25 points cleaner than usual is far out, and most fall
    /// within 10.
    private static let reach = 25.0
    /// Below usual to above it, through a pale gray at usual: the app's
    /// chart series above, never the accent, which the person picks (a
    /// graphite one ran gray to gray), and red below, as the app marks
    /// what went less well. The ends hold 3:1 or more on the page light
    /// and dark; the cells near usual are pale, so each is told by the
    /// count of reps on it and its line in the values.
    private static let ramp = Gradient(colors: [
        Color.red, Color.gray.opacity(0.25), Color.chartSeries,
    ])

    /// A weekday and part of the day with no reps.
    private struct EmptyCell: Identifiable {
        let weekday: Int
        let part: BestTimes.PartOfDay
        var id: String { "\(weekday) \(part)" }
    }

    var body: some View {
        ChartCard(title: "When you play cleanest", whatFillsIt: whatFillsIt) {
            VStack(alignment: .leading, spacing: 8) {
                answer
                grid
            }
        } values: {
            ForEach(slots.sorted { $0.slot.difference > $1.slot.difference }) { slot in
                LabeledContent(Self.name(of: slot.weekday, slot.part), value: Self.value(of: slot))
            }
        }
    }

    /// The cells, placed by number, each row and column a unit: on a
    /// category axis, Swift Charts keeps room in each row for its name
    /// and draws the cell as a strip at the row's foot, where it reads as
    /// the next row's.
    private var grid: some View {
        Chart {
            ForEach(slots) { Self.cell($0) }
            ForEach(Self.emptyCells(besides: slots)) { Self.cell($0) }
        }
        .chartXScale(domain: 0...Self.days.count)
        .chartYScale(domain: 0...Self.parts.count)
        // A hairline at each edge of a column or row, which outlines a
        // cell with no reps, and each name between its two: a day's
        // centered on its column, a part of the day's at its row's
        // middle, where `centered` has no effect.
        .chartXAxis {
            AxisMarks(values: Array(0...Self.days.count)) { value in
                AxisGridLine().foregroundStyle(.separator)
                AxisValueLabel(centered: true) { Text(Self.label(value, in: Self.days)) }
            }
        }
        .chartYAxis {
            AxisMarks(values: Array(0...Self.parts.count)) { _ in
                AxisGridLine().foregroundStyle(.separator)
            }
            AxisMarks(
                position: .leading, values: Self.parts.indices.map { Double($0) + 0.5 }
            ) { value in
                AxisValueLabel { Text(Self.label(value, in: Self.parts.reversed())) }
            }
        }
        // The whole scale, not the span of these slots, so a color means
        // the same difference whatever was played.
        .chartForegroundStyleScale(domain: -Self.reach...Self.reach, range: Self.ramp)
        .chartLegend(position: .bottom, alignment: .leading) { legend }
        .frame(height: 160)
    }

    /// The chart's question answered in a line: the time that went
    /// cleanest past usual on evidence, starred as its cell is; that none
    /// stands out yet, and what it takes; or, where the range holds too
    /// few weeks for any time to have reps on `BestTimes.daysToName`
    /// days, that so. With the range's days, as a week's grid over a
    /// bounded range is only those days.
    private var answer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let cleanest = slots.first(where: \.isCleanest) {
                Image(systemName: "star.fill").accessibilityHidden(true)
                Text(Self.cleanestSaid(cleanest, over: range))
            } else {
                Text(Self.noneSaid(over: range))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// What fills the grid, and how far there is to go, until there are
    /// enough slots to draw it.
    private var whatFillsIt: String? {
        let soFar = SoFar(slots.count, of: BestTimes.slotsToChart)
        guard !soFar.isEnough else { return nil }
        return
            "When your reps go cleanest shows here once you've marked reps Clean or Miss at \(soFar.needed) different times of the week, a day and a part of the day each: \(soFar.said("times"))."
    }

    /// The scale with usual at its middle, what a blank cell means, and
    /// what the numbers, the colors and a dashed cell say.
    private var legend: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    scale
                    blank
                }
                VStack(alignment: .leading, spacing: 4) {
                    scale
                    blank
                }
            }
            Text(
                "Each number is how many reps you played at that time. Colors allow for hard songs and drills: a song you often miss won't make its time look bad. A time with a dashed edge has fewer than \(BestTimes.repsToSay) reps: too few to go by."
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption)
        // The text color itself: `.primary` here is the chart's blue.
        .foregroundStyle(Color.primary)
        .accessibilityElement(children: .combine)
    }

    /// From less clean to cleaner than usual, usual marked at the middle:
    /// each cell is read against how clean what was played usually goes.
    private var scale: some View {
        HStack(spacing: 6) {
            Text("Less clean than usual")
            LinearGradient(gradient: Self.ramp, startPoint: .leading, endPoint: .trailing)
                .frame(width: 96, height: 8)
                .clipShape(.capsule)
                .overlay { Capsule().fill(Color.primary).frame(width: 2, height: 12) }
                .overlay(alignment: .bottom) {
                    Text("Usual").fixedSize().offset(y: 15)
                }
                .accessibilityHidden(true)
            Text("Cleaner than usual")
        }
        // Room for "Usual", drawn under the scale's middle.
        .padding(.bottom, 14)
    }

    /// A blank cell's key: no reps marked there, as practice without
    /// Clean or Miss leaves it.
    private var blank: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).strokeBorder(.separator)
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
            Text("Blank: no reps marked")
        }
    }

    /// The slot's cell, colored by how much cleaner than usual it went,
    /// with how many reps and, on the time that went cleanest, a star; a
    /// time with few reps drawn paler, at half the scale's reach at
    /// most, so it's never the loudest cell, and dashed.
    @ChartContentBuilder
    private static func cell(_ slot: ProgressModel.BestSlot) -> some ChartContent {
        let isFew = slot.slot.reps < BestTimes.repsToSay
        let most = isFew ? reach / 2 : reach
        rectangle(weekday: slot.weekday, part: slot.part)
            .foregroundStyle(
                by: .value("Than usual", min(max(slot.slot.leaning * 100, -most), most))
            )
            .accessibilityLabel(name(of: slot.weekday, slot.part))
            .accessibilityValue(value(of: slot))
            .annotation(position: .overlay) {
                // On a material, so the number reads on any shade; the
                // cell's value says it to VoiceOver.
                HStack(spacing: 2) {
                    if slot.isCleanest { Image(systemName: "star.fill").imageScale(.small) }
                    Text("\(slot.slot.reps)").monospacedDigit()
                }
                .font(.caption2)
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 4)
                .background(.regularMaterial, in: .capsule)
                .accessibilityHidden(true)
            }
        if isFew { dashedEdge(weekday: slot.weekday, part: slot.part) }
    }

    /// A dashed edge around a cell, in the label color: a second cue
    /// beside its paler color that its reps are too few to go by, as a
    /// pale cell also reads as one near usual.
    @ChartContentBuilder
    private static func dashedEdge(weekday: Int, part: BestTimes.PartOfDay) -> some ChartContent {
        let edges = edges(weekday: weekday, part: part)
        let dashes = StrokeStyle(lineWidth: 1, dash: [3, 2])
        ForEach([edges.bottom, edges.top], id: \.self) { y in
            RuleMark(
                xStart: .value("Day", edges.left), xEnd: .value("Day", edges.right),
                y: .value("Time of day", y)
            )
            .foregroundStyle(Color.primary)
            .lineStyle(dashes)
        }
        ForEach([edges.left, edges.right], id: \.self) { x in
            RuleMark(
                x: .value("Day", x), yStart: .value("Time of day", edges.bottom),
                yEnd: .value("Time of day", edges.top)
            )
            .foregroundStyle(Color.primary)
            .lineStyle(dashes)
        }
    }

    /// A cell with no reps marked: left empty, outlined by the grid's
    /// hairlines. Practice without Clean or Miss (a minute of changes,
    /// cards, a session left unmarked) leaves it so, so it says no reps
    /// were marked, never that there was no practice.
    private static func cell(_ empty: EmptyCell) -> some ChartContent {
        rectangle(weekday: empty.weekday, part: empty.part)
            .foregroundStyle(.clear)
            .accessibilityLabel(name(of: empty.weekday, empty.part))
            .accessibilityValue("No reps marked")
    }

    /// A cell's rectangle: its column and row a unit each, a hairline of
    /// the surface around it.
    private static func rectangle(weekday: Int, part: BestTimes.PartOfDay) -> RectangleMark {
        let edges = edges(weekday: weekday, part: part)
        return RectangleMark(
            xStart: .value("Day", edges.left), xEnd: .value("Day", edges.right),
            yStart: .value("Time of day", edges.bottom), yEnd: .value("Time of day", edges.top))
    }

    /// Where a cell's edges are: its column and row a unit each, less a
    /// hairline of the surface around it.
    private static func edges(weekday: Int, part: BestTimes.PartOfDay) -> CellEdges {
        let column = Double(weekdays.firstIndex(of: weekday) ?? weekday - 1)
        let row = Double(row(of: part))
        return CellEdges(
            left: column + 0.01, right: column + 0.99, bottom: row + 0.04, top: row + 0.96)
    }

    /// Where a cell's edges are, in the grid's units.
    private struct CellEdges {
        let left: Double
        let right: Double
        let bottom: Double
        let top: Double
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

    /// "on Friday evenings".
    static func when(_ slot: ProgressModel.BestSlot, calendar: Calendar = .current) -> String {
        "on \(calendar.weekdaySymbols[slot.weekday - 1]) \(ProgressModel.name(slot.part))"
    }

    /// What a slot counted, in reps, beside how many what was played
    /// there usually goes clean: "23 of 24 clean on 4 days, where what
    /// you played then usually goes about 20 of 24".
    static func said(_ slot: BestTimes.Slot) -> String {
        let usual = Int(slot.usualCleanReps.rounded())
        let days = slot.days == 1 ? "1 day" : "\(slot.days) days"
        return
            "\(slot.cleanReps) of \(slot.reps) clean on \(days), where what you played then usually goes about \(usual) of \(slot.reps)"
    }

    /// The answer when `cleanest` stands out, over `range`: "In the last
    /// 30 days, you play cleanest on Friday evenings: …".
    static func cleanestSaid(
        _ cleanest: ProgressModel.BestSlot, over range: ProgressModel.Range
    )
        -> String
    {
        let you = range.said.map { "In \($0), you" } ?? "You"
        return "\(you) play cleanest \(when(cleanest)): \(said(cleanest.slot))."
    }

    /// The answer when no time stands out over `range`: what it takes, or,
    /// over a range too short for a time to have reps on
    /// `BestTimes.daysToName` days, that so.
    static func noneSaid(over range: ProgressModel.Range) -> String {
        if let days = range.days, let said = range.said, days / 7 < BestTimes.daysToName {
            return
                "In \(said), each time of the week is one day, too few to go by: choose Last 30 Days or longer to see when you play cleanest."
        }
        let no = range.said.map { "In \($0), no" } ?? "No"
        let floor = Noticed.repFloor
        return
            "\(no) time of the week stands out yet: none with \(floor) reps or more over \(BestTimes.daysToName) days or more went clearly cleaner than usual (\(floor * Noticed.gap / 100) more clean reps in \(floor) at least, more than luck explains)."
    }

    /// A cell's value, listed and to VoiceOver: what it counted, whether
    /// it is the time that stands out, and whether its reps are too few
    /// to go by.
    private static func value(of slot: ProgressModel.BestSlot) -> String {
        let cleanest = slot.isCleanest ? "; your cleanest time" : ""
        let few = slot.slot.reps < BestTimes.repsToSay ? "; too few reps to go by" : ""
        return said(slot.slot) + cleanest + few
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

// A player clean 85% of the time: before, every cell sat at the
// "Cleaner than usual" end of a 0–100 ramp.
#Preview("Clean 85% of the time, over 30 days") {
    BestTimesChart(slots: eveningsAndMorningsAllWeek(), range: .lastThirtyDays)
        .frame(width: 812)
        .padding()
}

// The accent as light as the page: the cells are the chart series', so
// they read the same whichever accent the person picks.
#Preview("Clean 85% of the time, yellow and graphite") {
    VStack(spacing: 16) {
        BestTimesChart(slots: eveningsAndMorningsAllWeek()).tint(.yellow)
        BestTimesChart(slots: eveningsAndMorningsAllWeek()).tint(.gray)
    }
    .frame(width: 812)
    .padding()
}

#Preview("Nothing stands out yet") {
    BestTimesChart(
        slots: eveningsAndMorningsAllWeek().map {
            bestSlot($0.weekday, $0.part, reps: $0.slot.reps, difference: $0.slot.difference / 3)
        },
        range: .lastThirtyDays
    )
    .frame(width: 812)
    .padding()
}

// Over 7 days each time of the week is one day, too few to name one.
#Preview("Over the last 7 days") {
    BestTimesChart(
        slots: eveningsAndMorningsAllWeek().map {
            bestSlot($0.weekday, $0.part, reps: $0.slot.reps, difference: $0.slot.difference)
        },
        range: .lastSevenDays
    )
    .frame(width: 812)
    .padding()
}

// The narrowest window's Progress: the legend's keys wrap under the scale.
#Preview("Clean 85% of the time, at the narrowest") {
    BestTimesChart(slots: eveningsAndMorningsAllWeek(), range: .lastThirtyDays)
        .frame(width: 520)
        .padding()
}

#Preview("Not enough yet") {
    BestTimesChart(slots: [
        bestSlot(2, .evening, reps: 9, difference: 0.05),
        bestSlot(4, .evening, reps: 14, difference: -0.05),
    ])
    .frame(width: 812)
    .padding()
}

/// A slot of a player clean 85% of the time, `difference` from usual,
/// its reps on a day for each 10.
private func bestSlot(
    _ weekday: Int, _ part: BestTimes.PartOfDay, reps: Int, difference: Double,
    isCleanest: Bool = false
) -> ProgressModel.BestSlot {
    let cleanReps = Int(((0.85 + difference) * Double(reps)).rounded())
    let spread = (Double(reps) * 0.85 * 0.15).squareRoot() / Double(reps)
    return ProgressModel.BestSlot(
        weekday: weekday, part: part,
        slot: BestTimes.Slot(
            reps: reps, cleanReps: cleanReps, difference: difference,
            days: max(reps / 10, 1), chanceSpread: spread),
        isCleanest: isCleanest)
}

/// A week of evenings and mornings for the previews, each within 10
/// points of usual, Friday evening 15 points up on 40 reps and starred,
/// one morning of a single rep, and the scale's two ends on a few reps
/// each, dashed and drawn paler, the least clean beside a cell with no
/// reps marked.
private func eveningsAndMorningsAllWeek() -> [ProgressModel.BestSlot] {
    let slots: [ProgressModel.BestSlot] = (1...7).flatMap { (weekday: Int) in
        let evening =
            weekday == 6
            ? bestSlot(weekday, .evening, reps: 40, difference: 0.15, isCleanest: true)
            : bestSlot(
                weekday, .evening, reps: 12 + weekday * 3, difference: Double(weekday - 4) * 0.025)
        let morning = bestSlot(
            weekday, .morning, reps: weekday == 4 ? 1 : 12,
            difference: Double(weekday % 3 - 1) * 0.1)
        return [evening, morning]
    }
    let ends = [
        bestSlot(2, .afternoon, reps: 6, difference: -0.3),
        bestSlot(6, .lateNight, reps: 8, difference: 0.15),
    ]
    return slots + ends
}
