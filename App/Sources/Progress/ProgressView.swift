import Charts
import Journal
import Library
import Practice
import SwiftUI

/// Progress: are you getting better, the totals, the charts and what we
/// noticed (docs/design.md, *Progress*). Each chart has its values as a
/// table too, and a chart with nothing to show says so instead of drawing
/// zeros.
struct PracticeProgressView: View {
    @Bindable var model: ProgressModel
    let person: Person?
    /// The library's songs, for the tempo chart's names and full speeds.
    var songs: [Song] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeader(title: "Progress") {
                    Picker("Range", selection: $model.range) {
                        ForEach(ProgressModel.Range.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                gettingBetter
                totals
                BestTempoChart(model: model, songs: songs) { model.refresh(for: person) }
                ChartCard(title: "Minutes a day", isEmpty: model.minutesByDay.isEmpty) {
                    Chart(model.minutesByDay) { day in
                        BarMark(
                            x: .value("Day", day.day, unit: .day),
                            y: .value("Practiced", day.practiced))
                        PointMark(
                            x: .value("Day", day.day, unit: .day), y: .value("Planned", day.planned)
                        )
                        .symbol(.circle)
                        .foregroundStyle(.secondary)
                    }
                } values: {
                    ForEach(model.minutesByDay) { day in
                        LabeledContent(
                            day.day.formatted(.dateTime.month().day()),
                            value:
                                "\(Int(day.practiced.rounded())) of \(Int(day.planned)) min planned"
                        )
                    }
                }
                ChartCard(title: "Clean reps by session", isEmpty: model.cleanBySession.count < 2) {
                    Chart(model.cleanBySession) { session in
                        LineMark(
                            x: .value("Session", session.date),
                            y: .value("Clean", session.share * 100))
                        PointMark(
                            x: .value("Session", session.date),
                            y: .value("Clean", session.share * 100))
                    }
                    .chartYScale(domain: 0...100)
                    .chartYAxisLabel("% clean")
                } values: {
                    ForEach(model.cleanBySession) { session in
                        LabeledContent(
                            session.date.formatted(.dateTime.month().day().hour().minute()),
                            value: "\(Int((session.share * 100).rounded()))% clean")
                    }
                }
                ChartCard(title: "Steps on time", isEmpty: model.paces.isEmpty) {
                    Chart(StepPace.allCases, id: \.self) { pace in
                        BarMark(
                            x: .value("Steps", model.paces[pace] ?? 0),
                            y: .value("Pace", Self.name(pace))
                        )
                        .foregroundStyle(
                            pace == .over ? Color.red : pace == .onTime ? .green : .accentColor)
                    }
                    .frame(height: 120)
                } values: {
                    ForEach(StepPace.allCases, id: \.self) { pace in
                        LabeledContent(Self.name(pace), value: "\(model.paces[pace] ?? 0) steps")
                    }
                }
                FeelingsChart(weeks: model.feelingsByWeek)
                ChangesChart(days: model.changeDays)
                CardsChart(tally: model.cards)
                StagesChart(songs: model.songsByStatus, scales: model.scaleStages)
                BestTimesChart(slots: model.bestTimes)
                noticed
            }
            .padding(24)
            .frame(maxWidth: 860, alignment: .leading)
        }
        .task(id: person?.id) { model.refresh(for: person) }
        .onChange(of: model.range) { model.refresh(for: person) }
    }

    private var gettingBetter: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Are you getting better?").font(.title2.weight(.semibold))
            Text("The last 7 days against the 30 before them.").foregroundStyle(.secondary)
            ForEach(model.measures) { measure in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(measure.name).fontWeight(.medium)
                        Text(measure.evidence).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label(Self.verdict(measure.trend), systemImage: Self.symbol(measure.trend))
                        .foregroundStyle(measure.trend == .notEnoughYet ? .secondary : .primary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var totals: some View {
        Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 10) {
            GridRow {
                Total(value: "\(model.minutesPracticed) min", label: "Practiced")
                Total(
                    value: "\(model.streak.current)",
                    label: "Days in a row (longest \(model.streak.longest))")
                Total(value: "\(model.sessionCount)", label: "Sessions")
                Total(value: "\(model.lessons)", label: "Lessons")
                Total(value: "\(model.cards.learned)", label: "Cards learned")
            }
            if !model.songsByStatus.isEmpty {
                GridRow {
                    ForEach(model.songsByStatus, id: \.0) { status, count in
                        Total(value: "\(count)", label: SongStatusModel.title(status))
                    }
                }
            }
        }
    }

    private var noticed: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What we noticed").font(.title2.weight(.semibold))
            if model.findings.isEmpty {
                Text("Not enough yet. Findings appear after a couple of weeks of sessions.")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.findings, id: \.self) { Text($0) }
        }
    }

    static func verdict(_ trend: Trend) -> String {
        switch trend {
        case .clearlyBetter: "Clearly better"
        case .better: "Better"
        case .aboutTheSame: "About the same"
        case .lower: "Lower than usual"
        case .notEnoughYet: "Not enough yet"
        }
    }

    static func symbol(_ trend: Trend) -> String {
        switch trend {
        case .clearlyBetter: "arrow.up.circle.fill"
        case .better: "arrow.up.right.circle"
        case .aboutTheSame: "equal.circle"
        case .lower: "arrow.down.right.circle"
        case .notEnoughYet: "ellipsis.circle"
        }
    }

    static func name(_ pace: StepPace) -> String {
        switch pace {
        case .early: "Early"
        case .onTime: "On time"
        case .over: "Over"
        }
    }
}

/// A big number and what it counts.
private struct Total: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        // Read as "Sessions, 1": what it counts, then the count.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

/// A chart with its title, or a line saying there is nothing yet, and its
/// values as a list for anyone who would rather read them.
struct ChartCard<ChartContent: View, Values: View>: View {
    let title: String
    let isEmpty: Bool
    @ViewBuilder let chart: ChartContent
    @ViewBuilder let values: Values
    @State private var showsValues = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            if isEmpty {
                Text("Nothing to show yet.").foregroundStyle(.secondary)
            } else {
                chart.frame(minHeight: 160)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("Chart: \(title)")
                DisclosureGroup("Values", isExpanded: $showsValues) {
                    VStack(alignment: .leading, spacing: 4) { values }
                }
            }
        }
    }
}
