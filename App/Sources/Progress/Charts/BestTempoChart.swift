import Charts
import Journal
import Library
import SwiftUI

/// A song's best tempo for 5 clean in a row, day by day, against its full
/// speed (docs/design.md, *Progress*: the tempo line, with the goal line):
/// the coach's own measure, which one lucky run would overstate. Each
/// day's cold run is a point beside it, where the song stood before
/// warming up: a ring when clean, a square when clean with the guitar off,
/// a small gray cross when not. With several songs, Choose Song… beside
/// the title picks one, since tempos of different songs don't compare.
struct BestTempoChart: View {
    @Bindable var model: ProgressModel
    /// The library's songs, for names and full speeds.
    let songs: [Song]
    /// Reads the model again after another song is chosen.
    let refresh: () -> Void
    @State private var hovered: Date?
    @State private var isChoosingSong = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ChartCard(title: title, isEmpty: model.bestTempos.isEmpty) {
                Chart {
                    ForEach(model.bestTempos, id: \.day) { point in
                        LineMark(
                            x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm)
                        )
                        .foregroundStyle(by: .value("Run", Self.held))
                        PointMark(
                            x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm)
                        )
                        .foregroundStyle(by: .value("Run", Self.held))
                        .symbol(by: .value("Run", Self.held))
                    }
                    ForEach(model.coldRuns, id: \.day) { point in
                        PointMark(
                            x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm)
                        )
                        .foregroundStyle(by: .value("Run", ColdRunKind(point).name))
                        .symbol(by: .value("Run", ColdRunKind(point).name))
                        // Clean, wider than the line's dot with a gap, so a
                        // cold run at the day's held tempo shows around it,
                        // not under it; a miss smaller.
                        .symbolSize(point.isClean ? 240 : 80)
                    }
                    if let fullSpeed {
                        // Gray, a reference, not a third tempo.
                        RuleMark(y: .value("Full speed", fullSpeed))
                            .foregroundStyle(Color.gray)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("Full speed, \(fullSpeed) BPM").font(.caption)
                            }
                    }
                    if let hovered, let said = describe(hovered) {
                        RuleMark(x: .value("Day", hovered, unit: .day))
                            .foregroundStyle(.secondary.opacity(0.5))
                            // A chart mark keeps its label but not a value
                            .accessibilityLabel("Pointed at \(said)")
                            .annotation(
                                position: .top, overflowResolution: .init(x: .fit, y: .disabled)
                            ) {
                                HoverNote(text: said)
                            }
                    }
                }
                // The same color, told apart by shape: all the song's
                // tempo, warm and cold; a miss gray, never red.
                .chartForegroundStyleScale(
                    domain: [Self.held] + ColdRunKind.allCases.map(\.name),
                    range: [Color.accentColor] + ColdRunKind.allCases.map(\.color)
                )
                .chartSymbolScale(
                    domain: [Self.held] + ColdRunKind.allCases.map(\.name),
                    range: [AnyChartSymbolShape(.circle)] + ColdRunKind.allCases.map(\.shape)
                )
                .chartLegend(position: .bottom, alignment: .leading) { legend }
                .chartLegend(model.coldRuns.isEmpty ? .hidden : .visible)
                .chartYAxisLabel("BPM")
                // From near the slowest, not zero, which flattened a climb
                // from 55 to 76 into a level line.
                .chartYScale(domain: .automatic(includesZero: false))
                .dayHover(days, selected: $hovered)
                .frame(height: 160)
            } values: {
                ForEach(days, id: \.self) { day in
                    LabeledContent(
                        day.formatted(.dateTime.weekday(.wide).month().day()),
                        value: values(on: day))
                }
                if let fullSpeed { LabeledContent("Full speed", value: "\(fullSpeed) BPM") }
            } accessory: {
                // A sheet with a search, not radio buttons: the songs with a
                // line grow with the library. Not a pop-up, which fails the
                // audit. A verb, as a push button's title is; the title
                // already names the song.
                if model.tempoSongs.count > 1 {
                    Button("Choose Song…") { isChoosingSong = true }
                }
            }
            if let reached = fullSpeedReached { TintedIconLabel.success(reached) }
        }
        .sheet(isPresented: $isChoosingSong) {
            ChartSongSheet(paths: model.tempoSongs, chosen: model.tempoSong, name: name) {
                model.tempoSong = $0
                refresh()
            }
        }
    }

    /// The line's name, as the legend says it.
    private static var held: String { "\(AppSettings.rules.cleanToPass) clean in a row" }

    /// The marks' names in the primary color, where the chart's own legend
    /// draws them in a gray too faint at its size; the line, and the kinds
    /// of cold run charted.
    private var legend: some View {
        let charted = Set(model.coldRuns.map(ColdRunKind.init))
        return HStack(spacing: 16) {
            LegendEntry(name: Self.held, symbol: "circle.fill", color: .accentColor)
            ForEach(ColdRunKind.allCases.filter { charted.contains($0) }, id: \.self) {
                LegendEntry(name: $0.name, symbol: $0.legendSymbol, color: $0.color)
            }
        }
        .font(.callout)
    }

    /// Every day with a point, either series', oldest first.
    private var days: [Date] {
        Set(model.bestTempos.map(\.day) + model.coldRuns.map(\.day)).sorted()
    }

    /// "92 BPM; cold run clean at 80 BPM, with the guitar off", or either
    /// alone: `day`'s points.
    private func values(on day: Date) -> String {
        let held = model.bestTempos.first { $0.day == day }.map { "\($0.bpm) BPM" }
        let cold = model.coldRuns.first { $0.day == day }.map { point in
            "cold run \(point.isClean ? "clean" : "not clean") at \(point.bpm) BPM"
                + (point.guitar == .silent ? ", with the guitar off" : "")
        }
        let said = [held, cold].compactMap(\.self).joined(separator: "; ")
        return said.prefix(1).uppercased() + said.dropFirst()
    }

    /// "Dec 3: 92 BPM; cold run clean at 80 BPM", if `day` has a point.
    private func describe(_ day: Date) -> String? {
        guard days.contains(day) else { return nil }
        return "\(day.formatted(.dateTime.month().day())): \(values(on: day))"
    }

    private var title: String {
        let measure = "Best tempo for \(AppSettings.rules.cleanToPass) clean in a row"
        return model.tempoSong.map { "\(measure): \(name($0))" } ?? measure
    }

    /// What reaching full speed has done, once it has: 5 clean in a row,
    /// then a clean cold run with the guitar off, the last step, after
    /// which the line says so rather than ask for it again, and asks for
    /// the song to be marked Able to Play until it is.
    private var fullSpeedReached: String? {
        guard let fullSpeed, let best = model.bestTempoEver, best >= fullSpeed else { return nil }
        let inARow = "Full speed, \(AppSettings.rules.cleanToPass) clean in a row"
        guard let cold = model.guitarOffColdRunEver, cold >= fullSpeed else {
            return
                "\(inARow). Next: a clean cold run at full speed, with the guitar turned off so you play its part."
        }
        let done =
            "\(inARow), and a clean cold run at full speed with the guitar off: you can play this song."
        return model.tempoSongCanPlay ? done : "\(done) Mark it Able to Play."
    }

    /// The song's own tempo: the goal.
    private var fullSpeed: Int? {
        songs.first { $0.relativePath == model.tempoSong }?.info.tempoBPM.map {
            Int($0.rounded())
        }
    }

    private func name(_ path: String) -> String {
        songs.first { $0.relativePath == path }?.name ?? path
    }
}

/// How a day's cold run is charted: each kind a shape of its own, so color
/// is never all that tells them apart.
private enum ColdRunKind: CaseIterable {
    case clean, withTheGuitarOff, missed

    init(_ point: ColdRunPoint) {
        self =
            switch (point.isClean, point.guitar) {
            case (false, _): .missed
            case (true, .silent): .withTheGuitarOff
            case (true, .heard): .clean
            }
    }

    var name: String {
        switch self {
        case .clean: "Clean cold run"
        case .withTheGuitarOff: "Clean cold run, guitar off"
        case .missed: "Cold run, not clean"
        }
    }

    var shape: AnyChartSymbolShape {
        switch self {
        case .clean: AnyChartSymbolShape(.circle.strokeBorder(lineWidth: 2))
        case .withTheGuitarOff: AnyChartSymbolShape(.square.strokeBorder(lineWidth: 2))
        case .missed: AnyChartSymbolShape(.cross)
        }
    }

    /// The SF Symbol the legend draws for it.
    var legendSymbol: String {
        switch self {
        case .clean: "circle"
        case .withTheGuitarOff: "square"
        case .missed: "xmark"
        }
    }

    var color: Color { self == .missed ? .gray : .accentColor }
}

/// A legend entry: the mark's symbol, then its name.
private struct LegendEntry: View {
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

/// The songs with a tempo line, to chart one: a search above the list, as
/// the songs grow with the library. The list holds the focus, so arrows
/// move through it and Return chooses, as a double click does; the
/// search is a click away.
private struct ChartSongSheet: View {
    let paths: [String]
    let name: (String) -> String
    let choose: (String) -> Void
    @State private var selection: String?
    @State private var query = ""
    @FocusState private var listIsFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(
        paths: [String], chosen: String?, name: @escaping (String) -> String,
        choose: @escaping (String) -> Void
    ) {
        self.paths = paths
        self.name = name
        self.choose = choose
        _selection = State(initialValue: chosen)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Song to Chart").font(.title2.bold())
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                TextField("Search songs", text: $query)
                    .textFieldStyle(.roundedBorder)
            }
            List(shown, id: \.self, selection: $selection) { path in
                Text(name(path))
            }
            .listStyle(.bordered)
            .contextMenu(forSelectionType: String.self) { _ in
            } primaryAction: { chosen in
                if let path = chosen.first { chart(path) }
            }
            .frame(minHeight: 240)
            .focused($listIsFocused)
            // The list takes the keys, not the search, which AppKit makes
            // first responder as the sheet opens; it won't move focus to
            // the list while the list is still being added.
            .task {
                try? await Task.sleep(for: .milliseconds(50))
                listIsFocused = true
            }
            .accessibilityLabel("Songs to chart")
            // After the label, which would otherwise name this too.
            .overlay {
                if shown.isEmpty { Text("No songs match “\(query)”.") }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Choose") {
                    if let selection { chart(selection) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!shown.contains { $0 == selection })
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    /// Charts `path` and closes the sheet.
    private func chart(_ path: String) {
        choose(path)
        dismiss()
    }

    /// The songs whose names hold what is searched for, all of them before
    /// a search.
    private var shown: [String] {
        let words = query.trimmingCharacters(in: .whitespaces)
        return words.isEmpty ? paths : paths.filter { name($0).localizedStandardContains(words) }
    }
}

#Preview("Three songs with tempos") {
    let library = PreviewLibrary.practiced()
    let model = ProgressModel.preview(library)
    return BestTempoChart(model: model, songs: PreviewLibrary.songs) {
        model.refresh(for: library.person)
    }
    .frame(width: 812)
    .padding()
}

#Preview("A long song title") {
    let library = PreviewLibrary.practiced()
    let model = ProgressModel.preview(library)
    model.tempoSong = PreviewLibrary.longTitleSong.relativePath
    model.refresh(for: library.person)
    return BestTempoChart(model: model, songs: PreviewLibrary.songs) {
        model.refresh(for: library.person)
    }
    .frame(width: 812)
    .padding()
}

#Preview("A line without cold runs") {
    // Three days of five clean at the song's tempo, never a cold run
    let library = PreviewLibrary.empty()
    for daysAgo in [3, 2, 1] {
        library.practice(
            .song, minutes: 10, on: PreviewLibrary.typicalSong,
            at: .now.addingTimeInterval(Double(-daysAgo) * 86_400), cleanReps: 5,
            tempoBPM: 86 - daysAgo * 2)
    }
    let model = ProgressModel.preview(library)
    return BestTempoChart(model: model, songs: PreviewLibrary.songs) {
        model.refresh(for: library.person)
    }
    .frame(width: 812)
    .padding()
}

#Preview("Full speed reached") {
    // Morning Light as if its full speed were 72, which its 75 has passed,
    // though its cold run with the guitar off, at 71, hasn't
    fullSpeedPreview(72)
}

#Preview("Full speed, and the cold run with the guitar off") {
    // As if its full speed were 70, which that cold run has passed too
    fullSpeedPreview(70)
}

/// The chart charting Morning Light, as if its full speed were `bpm`.
@MainActor
private func fullSpeedPreview(_ bpm: Double) -> some View {
    let library = PreviewLibrary.practiced()
    let model = ProgressModel.preview(library)
    let reached = PreviewLibrary.songs.map { song in
        song.relativePath != PreviewLibrary.lessFamiliarSong.relativePath
            ? song
            : Song(
                name: song.name, relativePath: song.relativePath, folder: song.folder,
                stems: song.stems,
                info: SongInfo(tempoBPM: bpm, title: song.name, artist: song.info.artist),
                coverArt: nil)
    }
    model.tempoSong = PreviewLibrary.lessFamiliarSong.relativePath
    model.refresh(for: library.person)
    return BestTempoChart(model: model, songs: reached) {
        model.refresh(for: library.person)
    }
    .frame(width: 812)
    .padding()
}

#Preview("No tempos yet") {
    let library = PreviewLibrary.empty()
    let model = ProgressModel.preview(library)
    return BestTempoChart(model: model, songs: PreviewLibrary.songs) {
        model.refresh(for: library.person)
    }
    .frame(width: 812)
    .padding()
}

#Preview("Choosing a song to chart") {
    ChartSongSheet(
        paths: PreviewLibrary.songs.map(\.relativePath),
        chosen: PreviewLibrary.typicalSong.relativePath,
        name: { path in PreviewLibrary.songs.first { $0.relativePath == path }?.name ?? path },
        choose: { _ in })
}
