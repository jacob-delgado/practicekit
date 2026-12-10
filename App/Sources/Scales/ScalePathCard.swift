import Practice
import SwiftUI
import Theory

/// The stretch of the scale path beside the scale being learned: the one
/// before it, it, and the three after, each marked passed (on its day),
/// learning now, next, or not yet, with where each sits on the neck
/// (docs/design.md, *Guided step views*).
struct ScalePathCard: View {
    let rows: [ScalePath.Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GroupBox {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(rows, id: \.step.id) { row in
                        HStack(spacing: 8) {
                            // Not a radio button's look: the rows are a
                            // list to read, not a choice.
                            Image(systemName: Self.symbol(row.status))
                                .foregroundStyle(Self.color(row.status))
                                .accessibilityHidden(true)
                            Text(Self.title(row.step))
                                .fontWeight(row.status == .now ? .semibold : .regular)
                            Spacer()
                            Text(Self.note(row.status))
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Self.label(row))
                        .accessibilityAddTraits(.isStaticText)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                Text(heading).font(.headline)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(heading)
            Text("You'll play each passed scale from memory, then again in the weekly review.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "Your scale path: scale 2 of 16", counting the one learned now.
    private var heading: String {
        let path = ScalePath.beginner
        guard let now = rows.first(where: { $0.status == .now }),
            let index = path.firstIndex(of: now.step)
        else { return "Your scale path" }
        return "Your scale path: scale \(index + 1) of \(path.count)"
    }

    private static func symbol(_ status: ScalePath.Row.Status) -> String {
        switch status {
        case .passed: "checkmark.circle.fill"
        case .now: "arrow.right.circle.fill"
        case .next, .notYet: "circle"
        }
    }

    /// Green for passed, as the gate's checks are; the accent for the one
    /// learned now; gray for the rest.
    private static func color(_ status: ScalePath.Row.Status) -> Color {
        switch status {
        case .passed: .green
        case .now: .accentColor
        case .next, .notYet: .secondary
        }
    }

    /// "A minor pentatonic, position 1, frets 5–8": where on the neck, so
    /// a position high up it surprises no one.
    private static func title(_ step: ScaleStep) -> String {
        let frets = Fretboard.frets(of: step.scale, in: step.position)
        return "\(step.title), frets \(frets.lowerBound)–\(frets.upperBound)"
    }

    /// What the row says beside the scale: "Passed Nov 20", "Learning now", "Next".
    private static func note(_ status: ScalePath.Row.Status) -> String {
        switch status {
        case .passed(let date): "Passed \(day(date))"
        case .now: "Learning now"
        case .next: "Next"
        case .notYet: ""
        }
    }

    private static func label(_ row: ScalePath.Row) -> String {
        let title = title(row.step)
        return switch row.status {
        case .passed(let date): "Passed \(day(date)): \(title)."
        case .now: "Learning now: \(title)."
        case .next: "Next: \(title)."
        case .notYet: "Not yet: \(title)."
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
