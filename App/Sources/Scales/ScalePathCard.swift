import Practice
import SwiftUI

/// The stretch of the scale path beside the scale being learned: the one
/// before it, it, and the three after, each marked passed (on its day),
/// today's, next, or not yet (docs/design.md, *Guided step views*).
struct ScalePathCard: View {
    let rows: [ScalePath.Row]

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(rows, id: \.step.id) { row in
                    HStack(spacing: 8) {
                        Image(systemName: Self.symbol(row.status))
                            .foregroundStyle(row.status == .notYet ? .secondary : Color.accentColor)
                            .accessibilityHidden(true)
                        Text(row.step.title)
                        Spacer()
                        Text(Self.note(row.status))
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Self.label(row))
                    .accessibilityAddTraits(.isStaticText)
                }
                Text(
                    "One scale at a time. Each passed scale comes back from memory, then in the weekly review."
                )
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("Your scale path").font(.headline)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your scale path")
    }

    private static func symbol(_ status: ScalePath.Row.Status) -> String {
        switch status {
        case .passed: "checkmark.circle.fill"
        case .now: "circle.inset.filled"
        case .next, .notYet: "circle"
        }
    }

    /// What the row says beside the scale: "Passed Nov 20", "Today", "Next".
    private static func note(_ status: ScalePath.Row.Status) -> String {
        switch status {
        case .passed(let date): "Passed \(day(date))"
        case .now: "Today"
        case .next: "Next"
        case .notYet: ""
        }
    }

    private static func label(_ row: ScalePath.Row) -> String {
        switch row.status {
        case .passed(let date): "Passed \(day(date)): \(row.step.title)."
        case .now: "Today: \(row.step.title)."
        case .next: "Next: \(row.step.title)."
        case .notYet: "Not yet: \(row.step.title)."
        }
    }

    /// "today", or the day: "Nov 20".
    static func day(_ date: Date) -> String {
        Calendar.current.isDateInToday(date)
            ? "today" : date.formatted(.dateTime.month(.abbreviated).day())
    }
}

#Preview("The path's second scale, the first passed") {
    let path = ScalePath.beginner
    ScalePathCard(rows: [
        ScalePath.Row(step: path[0], status: .passed(.now.addingTimeInterval(-20 * 86_400))),
        ScalePath.Row(step: path[1], status: .now),
        ScalePath.Row(step: path[2], status: .next),
        ScalePath.Row(step: path[3], status: .notYet),
        ScalePath.Row(step: path[4], status: .notYet),
    ])
    .padding()
    .frame(width: 652)
}
