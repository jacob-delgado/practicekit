import Journal
import SwiftUI

/// The practice block at a glance (docs/design.md, *Journal*): each week's
/// full and short days, its best clean tempo, and a ring on the weeks that
/// met the weekly goal.
struct BlockView: View {
    let weeks: [BlockWeek]
    /// The week in progress, from 1.
    let current: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 6)], spacing: 10) {
                ForEach(weeks, id: \.number) { week in
                    WeekCell(
                        week: week, isCurrent: week.number == current, isAhead: isAhead(week))
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Block")
            // The cells are too narrow to label their figures, and each
            // reads them out in full to VoiceOver.
            Text(
                "Under each week: its days, a full day full height and a short day half, then its best clean tempo in BPM. A ring marks a week that met your goal."
            )
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
        }
    }

    private func isAhead(_ week: BlockWeek) -> Bool {
        current.map { week.number > $0 } ?? false
    }
}

private struct WeekCell: View {
    let week: BlockWeek
    let isCurrent: Bool
    let isAhead: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text("\(week.number)")
                .font(.caption.weight(isCurrent ? .bold : .regular))
                .monospacedDigit()
                .frame(width: 24, height: 24)
                .overlay {
                    Circle().strokeBorder(Color.accentColor, lineWidth: 2)
                        .opacity(week.metGoal ? 1 : 0)
                }
            DaysBar(full: week.fullDays, short: week.shortDays)
            Text(week.bestTempo.map(String.init) ?? " ")
                .font(.caption2).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(
            isCurrent ? Color.accentColor.opacity(0.12) : .clear,
            in: RoundedRectangle(cornerRadius: 6)
        )
        .opacity(isAhead ? 0.4 : 1)
        .help(spoken)
        // Read as text: "Week 1, this week: 0 full days, 1 short day".
        .accessibilityRepresentation {
            Text("Week \(week.number)\(isCurrent ? ", this week" : ""): \(spoken)")
        }
    }

    private var spoken: String {
        var parts = [days(week.fullDays, "full"), days(week.shortDays, "short")]
        if let tempo = week.bestTempo { parts.append("best clean tempo \(tempo) BPM") }
        if week.metGoal { parts.append("goal met") }
        return parts.joined(separator: ", ")
    }

    private func days(_ count: Int, _ kind: String) -> String {
        count == 1 ? "1 \(kind) day" : "\(count) \(kind) days"
    }
}

/// Seven segments, one a day: full days full height, short days half, so
/// they differ by shape as well as color.
private struct DaysBar: View {
    let full: Int
    let short: Int

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<7, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1)
                    .fill(index < full + short ? Color.accentColor : Color.secondary.opacity(0.25))
                    .frame(width: 4, height: index >= full && index < full + short ? 4 : 10)
            }
        }
        .frame(height: 10, alignment: .bottom)
    }
}

#Preview("Week 3 of 12") {
    BlockView(weeks: previewWeeks(practiced: 3), current: 3)
        .frame(width: 632)
        .padding()
}

#Preview("A whole block") {
    BlockView(weeks: previewWeeks(practiced: 12), current: 12)
        .frame(width: 632)
        .padding()
}

/// The days a week the sample person means to practice.
private let previewGoalDays = 5

/// A 12-week block whose first `practiced` weeks have practice, the
/// others ahead; a week meets the goal on five days, as
/// ``Journal/blockWeeks(for:at:blockWeeks:goalDays:calendar:)`` judges.
private func previewWeeks(practiced: Int) -> [BlockWeek] {
    let start = Calendar.current.date(byAdding: .weekOfYear, value: 1 - practiced, to: .now) ?? .now
    return (1...12).map { number in
        let week =
            Calendar.current.date(byAdding: .weekOfYear, value: number - 1, to: start) ?? start
        guard number <= practiced else {
            return BlockWeek(
                number: number, start: week, fullDays: 0, shortDays: 0, bestTempo: nil,
                metGoal: false)
        }
        let (fullDays, shortDays) = (2 + number % 4, number % 2)
        return BlockWeek(
            number: number, start: week, fullDays: fullDays, shortDays: shortDays,
            bestTempo: 70 + number * 3, metGoal: fullDays + shortDays >= previewGoalDays)
    }
}
