import Charts
import SwiftUI

/// A chart with its title, and its values as a list for anyone who would
/// rather read them; while there's too little to draw it, what fills it
/// and how far there is to go, where one line for every chart said
/// nothing a beginner could act on.
struct ChartCard<ChartContent: View, Values: View, Accessory: View, Footer: View>: View {
    let title: String
    /// What the chart shows, under its title, where a reader could take
    /// it for something else.
    var about: String?
    /// In place of the chart while there's too little to draw it: what
    /// fills it, and how far there is to go ("1 of 2 sessions so far");
    /// nil to draw it.
    var whatFillsIt: String?
    @ViewBuilder let chart: ChartContent
    @ViewBuilder let values: Values
    /// A control at the end of the title's row, acting on the chart.
    @ViewBuilder let accessory: Accessory
    /// Under the chart and above its values, what it says next: below
    /// them, opening the values pushed it far down.
    @ViewBuilder let footer: Footer
    @State private var showsValues = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                // A heading, so VoiceOver's headings list goes chart to
                // chart.
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                accessory
            }
            if let whatFillsIt {
                ChartNotYet(text: whatFillsIt)
            } else {
                if let about {
                    Text(about).fixedSize(horizontal: false, vertical: true)
                }
                // A labeled container, as one moved through is.
                chart.frame(minHeight: 160)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(title)
                    .accessibilityIdentifier("Chart: \(title)")
                footer
                Disclosure("Show values", isExpanded: $showsValues) {
                    VStack(alignment: .leading, spacing: 4) { values }
                }
            }
        }
        // Its own height, whatever it's offered: a chart of fixed-height
        // rows offered less drew over the title and the values.
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension ChartCard where Accessory == EmptyView, Footer == EmptyView {
    /// A chart with nothing beside its title, and nothing under it but
    /// its values.
    init(
        title: String, whatFillsIt: String? = nil, @ViewBuilder chart: () -> ChartContent,
        @ViewBuilder values: () -> Values
    ) {
        self.init(
            title: title, whatFillsIt: whatFillsIt, chart: chart, values: values,
            accessory: { EmptyView() }, footer: { EmptyView() })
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
    /// How an entry draws its mark, as the chart draws it.
    enum Mark {
        /// An SF Symbol.
        case symbol(String)
        /// An SF Symbol drawn heavy, as a cross the chart draws heavy is.
        case heavySymbol(String)
        /// A short dashed rule, as a reference line the chart dashes.
        case dashedRule
    }

    let name: String
    let mark: Mark
    let color: Color

    init(name: String, mark: Mark, color: Color) {
        self.name = name
        self.mark = mark
        self.color = color
    }

    init(name: String, symbol: String, color: Color) {
        self.init(name: name, mark: .symbol(symbol), color: color)
    }

    var body: some View {
        HStack(spacing: 4) {
            markDrawn.foregroundStyle(color).accessibilityHidden(true)
            // The chart tints its legend; the words stay primary.
            Text(name).foregroundStyle(Color.primary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var markDrawn: some View {
        switch mark {
        case .symbol(let name): Image(systemName: name)
        case .heavySymbol(let name): Image(systemName: name).fontWeight(.heavy)
        case .dashedRule:
            Path { path in
                path.move(to: CGPoint(x: 0, y: 1))
                path.addLine(to: CGPoint(x: 18, y: 1))
            }
            .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .frame(width: 18, height: 2)
        }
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
        LegendEntry(name: "Practiced", symbol: "square.fill", color: .success)
        LegendEntry(name: "Planned", symbol: "minus", color: .primary)
    }
    .font(.callout)
    .padding()
}

#Preview("What it shows, a button and a note under it") {
    ChartCard(
        title: "Fastest 5 clean runs in a row: Harbor Road",
        about: "Each day, the tempo you held for 5 clean runs in a row: the slowest of the 5."
    ) {
        Chart {
            LineMark(x: .value("Day", 1), y: .value("BPM", 70))
            LineMark(x: .value("Day", 2), y: .value("BPM", 76))
        }
    } values: {
        LabeledContent("Day 1", value: "70 BPM")
    } accessory: {
        Button("Choose Song or Section…") {}
    } footer: {
        Text("First held at full speed on Dec 6.")
    }
    .frame(width: 812)
    .padding()
}
