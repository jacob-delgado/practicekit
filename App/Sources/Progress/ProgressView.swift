import Charts
import Journal
import Library
import Practice
import SwiftUI

/// Progress: are you getting better, the totals, the charts and what we
/// noticed (docs/design.md, *Progress*). Each chart has its values as a
/// table too, and a chart with too little to show says what fills it
/// instead of drawing zeros. With no practice at all, one empty state
/// with the way to start, where nine empty charts gave none.
struct PracticeProgressView: View {
    let model: ProgressModel
    /// The library's songs, for the tempo chart's full speeds.
    var songs: [Song] = []
    /// What each song is called, listed or gone from the library.
    var names = SongNames()
    /// Goes to Today to start a session.
    let startSession: () -> Void

    var body: some View {
        Group {
            switch model.shown {
            case .notRead: notRead
            case .read(let figures) where figures.hasNothingYet: nothingYet
            case .read: page
            }
        }
        .navigationTitle("Progress")
        .task { model.refresh() }
        .onDisappear { model.stopReading() }
    }

    /// Before the first read ends: the title alone, never figures not
    /// read, and once the read has run long enough, how far it has come
    /// where the totals go.
    private var notRead: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("Progress").pageTitleStyle()
            if model.rangeRead?.isShown == true { ReadingProgress(model: model) }
        }
        .padding(24)
        .frame(maxWidth: 860, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var nothingYet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Progress").pageTitleStyle()
                .padding(24)
            EmptyStateView(
                title: "No Practice Yet", symbol: "chart.line.uptrend.xyaxis",
                message:
                    "Finish a session and your progress shows here: your tempos, your minutes, how clean your reps go, and whether you're getting better.",
                actions: [.init(title: "Start Today's Session", perform: startSession)])
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Progress").pageTitleStyle()
                gettingBetter
                rangeHeader
                if model.rangeRead?.isShown == true { ReadingProgress(model: model) }
                totals
                BestTempoChart(model: model, songs: songs, names: names) { model.refresh() }
                MinutesChart(
                    days: model.minutesByDay,
                    axis: model.dayAxis(for: model.minutesByDay.map(\.day)),
                    whenEmpty: model.emptyRange("No practice", toStart: MinutesChart.toStart))
                ChartCard(title: "Clean reps by session", whatFillsIt: cleanRepsFillIt) {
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
                    .dayAxis(model.dayAxis(for: model.cleanBySession.map(\.date)))
                } values: {
                    ForEach(model.cleanBySession) { session in
                        LabeledContent(
                            session.date.formatted(.dateTime.month().day().hour().minute()),
                            value: "\(Int((session.share * 100).rounded()))% clean")
                    }
                }
                ChartCard(
                    title: "Steps on time",
                    whatFillsIt: model.paces.isEmpty
                        ? model.emptyRange(
                            "No steps finished",
                            toStart:
                                "Finish a step of a session: whether it ended early, on time or over its minutes shows here."
                        )
                        : nil
                ) {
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
                FeelingsChart(
                    weeks: model.feelingsByWeek,
                    whenEmpty: model.emptyRange(
                        "No sessions said how they felt", toStart: FeelingsChart.toStart))
                ChangesChart(
                    days: model.changeDays, axis: model.dayAxis(for: model.changeDays.map(\.day)))
                CardsChart(tally: model.cards, rightFirstTime: model.cardsRightFirstTime)
                QuizProgress(
                    ratings: model.quizRatings, standings: model.quizStandings,
                    quizDays: model.quizDays,
                    axis: model.dayAxis(for: model.quizRatings.map(\.day)))
                StagesChart(songs: model.songsByStatus, scales: model.scaleStages)
                BestTimesChart(slots: model.bestTimes)
                noticed
            }
            .padding(24)
            .frame(maxWidth: 860, alignment: .leading)
        }
    }

    /// The clean-reps line needs two sessions with reps marked.
    private var cleanRepsFillIt: String? {
        let soFar = SoFar(model.cleanBySession.count, of: 2)
        guard !soFar.isEnough else { return nil }
        return
            "Each session's share of reps played clean shows here once you mark reps Clean or Miss in \(soFar.needed) sessions: \(soFar.said("sessions"))."
    }

    private var gettingBetter: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Are you getting better?").font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            // Its window is fixed, so it says so: the range below is the
            // charts'.
            Text(
                "Always the last 7 days against the 30 before them, whatever range you choose below."
            )
            if let firstComparison = model.firstComparison {
                Text(
                    "Too soon to compare. Practice each day and your first comparison comes \(firstComparison.formatted(.dateTime.month().day()))."
                )
                .fixedSize(horizontal: false, vertical: true)
            } else {
                measureRows
            }
        }
    }

    /// Each measure: its name, what it is built from, its verdict and the
    /// figures behind it.
    private var measureRows: some View {
        ForEach(model.measures) { measure in
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(measure.name).fontWeight(.medium)
                    Text(measure.evidence).font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    // Its words and symbol say "not enough yet";
                    // secondary gray at body size fails contrast.
                    Label(Self.verdict(measure.trend), systemImage: Self.symbol(measure.trend))
                    if let figures = measure.figures {
                        Text(figures).font(.caption).monospacedDigit()
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// The range, at the head of what it governs: the totals and the
    /// charts, not the comparison above, whose window is fixed.
    private var rangeHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Totals and charts").font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Picker(
                "Range",
                selection: Binding(
                    get: { model.rangeRead?.range ?? model.range }, set: { model.choose($0) })
            ) {
                ForEach(ProgressModel.Range.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
    }

    private var totals: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 28, verticalSpacing: 10) {
            GridRow {
                // "5 hours, 50 minutes", spelled out as a summary's time
                // is, where "350 min" left the sum to the reader.
                Total(
                    value: Duration.seconds(model.minutesPracticed * 60).formatted(
                        .units(allowed: [.hours, .minutes], width: .wide)),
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
                .accessibilityAddTraits(.isHeader)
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

#Preview("Three weeks of practice") {
    ProgressPreview(.practiced()) { model in
        PracticeProgressView(
            model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names,
            startSession: {})
    }
    .frame(width: 900, height: 900)
}

#Preview("Three weeks of practice, dark") {
    ProgressPreview(.practiced()) { model in
        PracticeProgressView(
            model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names,
            startSession: {})
    }
    .frame(width: 900, height: 900)
    .preferredColorScheme(.dark)
}

#Preview("One short session") {
    // A page, though most charts have too little to draw
    let library = PreviewLibrary.empty()
    library.practice(.warmUp, minutes: 5, at: .now.addingTimeInterval(-3_600))
    return ProgressPreview(library) { model in
        PracticeProgressView(
            model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names,
            startSession: {})
    }
    .frame(width: 900, height: 900)
}

#Preview("A week without practice, after practice before it") {
    let library = PreviewLibrary.empty()
    library.practice(.warmUp, minutes: 15, at: .now.addingTimeInterval(-20 * 86_400))
    return ProgressPreview(library, over: .week) { model in
        PracticeProgressView(
            model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names,
            startSession: {})
    }
    .frame(width: 900, height: 900)
}

#Preview("No practice yet") {
    ProgressPreview(.empty()) { model in
        PracticeProgressView(
            model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names,
            startSession: {})
    }
    .frame(width: 900, height: 900)
}

/// `content` on a Progress model for `library`'s person once its figures
/// are read, for previews: a model's read ends after the first frame.
struct ProgressPreview<Content: View>: View {
    let library: PreviewLibrary
    /// The tempo line charted once read, as a person would choose it;
    /// nil for the one the chart picks.
    let line: TempoLine?
    /// The range read, as a person would choose it.
    let range: ProgressModel.Range
    let content: (ProgressModel) -> Content
    @State private var model: ProgressModel?

    init(
        _ library: PreviewLibrary, charting line: TempoLine? = nil,
        over range: ProgressModel.Range = .month,
        @ViewBuilder content: @escaping (ProgressModel) -> Content
    ) {
        self.library = library
        self.line = line
        self.range = range
        self.content = content
    }

    var body: some View {
        Group {
            if let model { content(model) } else { Color.clear }
        }
        .task {
            let read = await ProgressModel.preview(library, over: range)
            if let line { read.chart(line) }
            model = read
        }
    }
}

/// The reading bar, reading the model's progress in a view of its own,
/// so only it is drawn again as each slice is read.
private struct ReadingProgress: View {
    let model: ProgressModel

    var body: some View {
        ReadingBar(read: model.sessionsRead)
    }
}

/// How far Progress's read has come, by the sessions read, named by the
/// month it is in: the tempo chart reads every rep ever played. Before a
/// slice is read, a bar that doesn't say how far.
private struct ReadingBar: View {
    let read: SessionsRead?

    var body: some View {
        Group {
            if let read {
                ProgressView(value: Double(read.done), total: Double(read.total)) {
                    Text(
                        "Reading your practice from \(read.month.formatted(.dateTime.month(.wide).year()))…"
                    )
                }
            } else {
                ProgressView { Text("Reading your practice…") }
            }
        }
        .progressViewStyle(.linear)
    }
}

#Preview("Reading a long history") {
    let march = Calendar.current.date(from: DateComponents(year: 2025, month: 3)) ?? .now
    return ReadingBar(read: SessionsRead(done: 241, total: 730, month: march))
        .frame(width: 812)
        .padding()
}

#Preview("Reading, before a slice") {
    ReadingBar(read: nil)
        .frame(width: 812)
        .padding()
}
