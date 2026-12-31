import SwiftUI

/// Progress's totals for the range chosen: in a row, or where the window
/// is too narrow for one, the time practiced on a line of its own above
/// the counts, as its words, spelled out, wrapped to three lines beside
/// them.
struct ProgressTotals: View {
    let model: ProgressModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: 28, verticalSpacing: 10) {
                GridRow {
                    practiced
                    counts
                }
                songTotals
            }
            VStack(alignment: .leading, spacing: 10) {
                practiced
                Grid(alignment: .topLeading, horizontalSpacing: 28, verticalSpacing: 10) {
                    GridRow { counts }
                    songTotals
                }
            }
        }
    }

    /// "5 hours, 50 minutes", spelled out as a summary's time is, where
    /// "350 min" left the sum to the reader.
    private var practiced: some View {
        Total(
            value: Duration.seconds(model.minutesPracticed * 60).formatted(
                .units(allowed: [.hours, .minutes], width: .wide)),
            label: "Practiced")
    }

    @ViewBuilder private var counts: some View {
        // Not "in a row": the method lets a run survive one day off a
        // week (Streak.days). Said as what the streak allows, never as
        // "One day off a week keeps it", which read as an instruction to
        // take one.
        Total(
            value: "\(model.streak.current)",
            label: "Day streak (longest ever \(model.streak.longest))",
            note: "Survives one missed day a week")
        Total(value: "\(model.sessionCount)", label: "Sessions")
        Total(value: "\(model.lessons)", label: "Lessons")
        Total(value: "\(model.cards.learned)", label: "Cards learned")
    }

    @ViewBuilder private var songTotals: some View {
        if !model.songsByStatus.isEmpty {
            GridRow {
                ForEach(model.songsByStatus, id: \.0) { status, count in
                    Total(value: "\(count)", label: PracticeProgressView.songs(status))
                }
            }
        }
    }
}

/// A big number and what it counts.
private struct Total: View {
    let value: String
    let label: String
    /// A line under the label on how it is counted.
    var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title.weight(.semibold)).monospacedDigit()
            // Primary: secondary gray is for large text only.
            Text(label).font(.caption)
            if let note {
                Text(note).font(.caption)
            }
        }
        // Read as "Sessions, 1": what it counts, then the count.
        .accessibilityElement(children: .combine)
        .accessibilityLabel([label, note].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(value)
    }
}

#Preview("In a row") {
    ProgressPreview(.practiced()) { model in ProgressTotals(model: model) }
        .frame(width: 812, alignment: .leading)
        .padding()
}

#Preview("In the narrowest window") {
    // The main window at its least, 760 points, less the sidebar's 240
    // and the page's margins.
    ProgressPreview(.practiced()) { model in ProgressTotals(model: model) }
        .frame(width: 472, alignment: .leading)
        .padding()
}
