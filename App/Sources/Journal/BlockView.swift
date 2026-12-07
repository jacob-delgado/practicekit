import Journal
import SwiftUI

/// The practice block at a glance (docs/design.md, *Journal*): each week's
/// full and short days, its fastest clean rep, and a ring on the weeks with
/// the practice days the method asks for.
struct BlockView: View {
    let weeks: [BlockWeek]
    /// The week in progress, from 1.
    let current: Int?
    /// The practice days that earn a week its ring.
    let goalDays: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 6)], spacing: 10) {
                ForEach(weeks, id: \.number) { week in
                    WeekCell(week: week, isCurrent: week.number == current, goalDays: goalDays)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Block")
            // Each cell reads its figures out in full to VoiceOver.
            BlockLegend(weeks: weeks.count, goalDays: goalDays)
                .accessibilityHidden(true)
        }
    }
}

/// What the figures under each week mean, each drawn as it is.
private struct BlockLegend: View {
    let weeks: Int
    let goalDays: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("A block is \(weeks) weeks of practice. Under each week:")
            HStack(spacing: 16) {
                HStack(spacing: 4) {
                    DaysBar(full: 1, short: 0, days: 1)
                    Text("A full day")
                }
                HStack(spacing: 4) {
                    DaysBar(full: 0, short: 1, days: 1)
                    Text("A short day")
                }
                HStack(spacing: 4) {
                    Circle().strokeBorder(Color.accentColor, lineWidth: 2).frame(
                        width: 16, height: 16)
                    Text("\(goalDays) or more practice days")
                }
            }
            Text(
                "A full day is 10 minutes or more, or a lesson. Any practice counts, even 5 minutes."
            )
            Text("The number: that week's fastest clean rep of any step, in BPM.")
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct WeekCell: View {
    let week: BlockWeek
    let isCurrent: Bool
    let goalDays: Int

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
                .font(.caption).monospacedDigit()
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(
            isCurrent ? Color.accentColor.opacity(0.12) : .clear,
            in: RoundedRectangle(cornerRadius: 6)
        )
        .help(spoken)
        // Read as text: "Week 1, this week: 0 full days, 1 short day".
        .accessibilityRepresentation {
            Text("Week \(week.number)\(isCurrent ? ", this week" : ""): \(spoken)")
        }
    }

    private var spoken: String {
        var parts = [days(week.fullDays, "full"), days(week.shortDays, "short")]
        if let tempo = week.bestTempo { parts.append("fastest clean rep \(tempo) BPM") }
        if week.metGoal { parts.append("\(goalDays) or more practice days") }
        return parts.joined(separator: ", ")
    }

    private func days(_ count: Int, _ kind: String) -> String {
        count == 1 ? "1 \(kind) day" : "\(count) \(kind) days"
    }
}

/// A segment a day, standing on one baseline: full days full height,
/// short days half, so they differ by shape as well as color.
private struct DaysBar: View {
    let full: Int
    let short: Int
    var days = 7

    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            ForEach(0..<days, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1)
                    .fill(index < full + short ? Color.accentColor : Color.secondary.opacity(0.25))
                    .frame(width: 5, height: index >= full && index < full + short ? 8 : 16)
            }
        }
        .frame(height: 16, alignment: .bottom)
    }
}

#Preview("Week 3 of 12") {
    BlockView(weeks: previewWeeks(practiced: 3), current: 3, goalDays: previewGoalDays)
        .frame(width: 632)
        .padding()
}

#Preview("A whole block") {
    BlockView(weeks: previewWeeks(practiced: 12), current: 12, goalDays: previewGoalDays)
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
