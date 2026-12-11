import Charts
import SwiftUI

/// A chart with its title, and its values as a list for anyone who would
/// rather read them; while there's too little to draw it, what fills it
/// and how far there is to go, where one line for every chart said
/// nothing a beginner could act on.
struct ChartCard<ChartContent: View, Values: View, Accessory: View>: View {
    let title: String
    /// In place of the chart while there's too little to draw it: what
    /// fills it, and how far there is to go ("1 of 2 sessions so far");
    /// nil to draw it.
    var whatFillsIt: String?
    @ViewBuilder let chart: ChartContent
    @ViewBuilder let values: Values
    /// A control at the end of the title's row, acting on the chart.
    @ViewBuilder let accessory: Accessory
    @State private var showsValues = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                accessory
            }
            if let whatFillsIt {
                ChartNotYet(text: whatFillsIt)
            } else {
                chart.frame(minHeight: 160)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("Chart: \(title)")
                DisclosureGroup("Show values", isExpanded: $showsValues) {
                    VStack(alignment: .leading, spacing: 4) { values }
                }
            }
        }
        // Its own height, whatever it's offered: a chart of fixed-height
        // rows offered less drew over the title and the values.
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension ChartCard where Accessory == EmptyView {
    /// A chart with nothing beside its title.
    init(
        title: String, whatFillsIt: String? = nil, @ViewBuilder chart: () -> ChartContent,
        @ViewBuilder values: () -> Values
    ) {
        self.init(
            title: title, whatFillsIt: whatFillsIt, chart: chart, values: values,
            accessory: { EmptyView() })
    }
}

/// A chart's empty state, under its title: a symbol, then what fills it,
/// in the HIG's layout at a card's size.
private struct ChartNotYet: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "chart.xyaxis.line")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            // Primary: secondary gray is for large text only.
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }
}

/// A chart's legend entry: the mark's symbol in its color, then its name
/// in the primary color, where the chart's own legend draws names in a
/// gray too faint at its size.
struct LegendEntry: View {
    let name: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(color).accessibilityHidden(true)
            // The chart tints its legend; the words stay primary.
            Text(name).foregroundStyle(Color.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("A chart") {
    ChartCard(title: "Minutes a day") {
        Chart {
            BarMark(x: .value("Day", "Mon"), y: .value("Minutes", 20))
            BarMark(x: .value("Day", "Tue"), y: .value("Minutes", 15))
        }
    } values: {
        LabeledContent("Mon", value: "20 min")
        LabeledContent("Tue", value: "15 min")
    }
    .frame(width: 812)
    .padding()
}

#Preview("Too little to draw yet") {
    ChartCard(
        title: "Clean reps by session",
        whatFillsIt:
            "Mark your runs Clean or Miss in 2 sessions to draw this: 1 of 2 sessions so far."
    ) {
        EmptyView()
    } values: {
        EmptyView()
    }
    .frame(width: 812)
    .padding()
}

#Preview("Legend entries") {
    HStack(spacing: 16) {
        LegendEntry(name: "Practiced", symbol: "square.fill", color: .accentColor)
        LegendEntry(name: "Planned", symbol: "minus", color: .primary)
    }
    .font(.callout)
    .padding()
}
