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
                MinutesChart(days: model.minutesByDay)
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
                    // Each pace's name just above its bar, as in StagesChart:
                    // as axis labels, a bar sat nearer the next pace's name.
                    Chart(StepPace.allCases, id: \.self) { pace in
                        BarMark(
                            x: .value("Steps", model.paces[pace] ?? 0),
                            y: .value("Pace", Self.name(pace)), height: .fixed(10)
                        )
                        .foregroundStyle(
                            pace == .over ? Color.red : pace == .onTime ? .green : .accentColor
                        )
                        .annotation(position: .top, alignment: .leading, spacing: 2) {
                            Text(Self.name(pace)).font(.caption)
                        }
                        .annotation(position: .trailing) {
                            Text("\(model.paces[pace] ?? 0)").font(.caption)
                        }
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .chartXScale(range: .plotDimension(endPadding: 24))
                    .frame(height: CGFloat(StepPace.allCases.count) * 34)
                    .padding(.top, 4)
                } values: {
                    ForEach(StepPace.allCases, id: \.self) { pace in
                        let steps = model.paces[pace] ?? 0
                        LabeledContent(
                            Self.name(pace), value: steps == 1 ? "1 step" : "\(steps) steps")
                    }
                }
                FeelingsChart(weeks: model.feelingsByWeek)
                ChangesChart(days: model.changeDays)
                CardsChart(tally: model.cards, rightFirstTime: model.cardsRightFirstTime)
                QuizProgress(
                    ratings: model.quizRatings, standings: model.quizStandings,
                    quizDays: model.quizDays)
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
            Text("The last 7 days against the 30 before them.")
            ForEach(model.measures) { measure in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(measure.name).fontWeight(.medium)
                        Text(measure.evidence).font(.caption)
                    }
                    Spacer()
                    // Its words and symbol say "not enough yet"; secondary
                    // gray at body size fails contrast.
                    Label(Self.verdict(measure.trend), systemImage: Self.symbol(measure.trend))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var totals: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 28, verticalSpacing: 10) {
            GridRow {
                // "5 hr, 50 min" for a total past an hour, where "350 min"
                // left the sum to the reader.
                Total(
                    value: Duration.seconds(model.minutesPracticed * 60).formatted(
                        .units(allowed: [.hours, .minutes], width: .abbreviated)),
                    label: "Practiced")
                // Not "in a row": the method lets a run survive one
                // day off a week (Streak.days).
                Total(
                    value: "\(model.streak.current)",
                    label: "Day streak (longest \(model.streak.longest))",
                    note: "One day off a week")
                Total(value: "\(model.sessionCount)", label: "Sessions")
                Total(value: "\(model.lessons)", label: "Lessons")
                Total(value: "\(model.cards.learned)", label: "Cards learned")
            }
            if !model.songsByStatus.isEmpty {
                GridRow {
                    ForEach(model.songsByStatus, id: \.0) { status, count in
                        Total(value: "\(count)", label: Self.songs(status))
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
            }
            ForEach(model.findings, id: \.self) { Text($0) }
        }
    }

    /// A status's total, named as songs and in the other totals' sentence
    /// case, where "3 Working On" didn't say three of what.
    static func songs(_ status: SongProgress.Status) -> String {
        switch status {
        case .wantToLearn: "Songs to learn"
        case .workingOn: "Songs working on"
        case .ableToPlay: "Songs you can play"
        case .fullyLearned: "Songs mastered"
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

/// A chart with its title, or a line saying there is nothing yet, and its
/// values as a list for anyone who would rather read them.
struct ChartCard<ChartContent: View, Values: View, Accessory: View>: View {
    let title: String
    let isEmpty: Bool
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
            if isEmpty {
                Text("Not enough practice yet to draw this.")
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
        title: String, isEmpty: Bool, @ViewBuilder chart: () -> ChartContent,
        @ViewBuilder values: () -> Values
    ) {
        self.init(
            title: title, isEmpty: isEmpty, chart: chart, values: values, accessory: { EmptyView() }
        )
    }
}

#Preview("Three weeks of practice") {
    let library = PreviewLibrary.practiced()
    return PracticeProgressView(
        model: .preview(library), person: library.person, songs: PreviewLibrary.songs
    )
    .frame(width: 900, height: 900)
}

#Preview("Three weeks of practice, dark") {
    let library = PreviewLibrary.practiced()
    return PracticeProgressView(
        model: .preview(library), person: library.person, songs: PreviewLibrary.songs
    )
    .frame(width: 900, height: 900)
    .preferredColorScheme(.dark)
}

#Preview("No practice yet") {
    let library = PreviewLibrary.empty()
    return PracticeProgressView(
        model: .preview(library), person: library.person, songs: PreviewLibrary.songs
    )
    .frame(width: 900, height: 900)
}
