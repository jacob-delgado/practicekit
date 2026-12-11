import Charts
import Journal
import Library
import SwiftUI

/// A song's best tempo for 5 clean in a row, day by day, against its full
/// speed (docs/design.md, *Progress*: the tempo line, with the goal line):
/// the coach's own measure, which one lucky run would overstate. Each
/// day's cold run is a point beside it, where the song stood before
/// warming up: a ring when clean, a square when clean with the guitar off,
/// a small gray cross when not. With several lines, Choose Song or
/// Section… beside the title picks one, a song's or one of its sections',
/// since tempos of different songs or sections don't compare. Behind a
/// section's line, its song's own in gray, so the gap between them shows.
struct BestTempoChart: View {
    @Bindable var model: ProgressModel
    /// The library's songs, for names and full speeds.
    let songs: [Song]
    /// Reads the model again after another song is chosen.
    let refresh: () -> Void
    @Environment(SongStatusModel.self) private var songStatus: SongStatusModel?
    @State private var hovered: Date?
    @State private var isChoosingSong = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ChartCard(title: title, whatFillsIt: model.bestTempos.isEmpty ? whatFillsIt : nil) {
                Chart {
                    tempoMarks
                    coldRunMarks
                    referenceMarks
                }
                // The same color, told apart by shape: all the song's
                // tempo, warm and cold; a miss gray, never red.
                // The whole song behind a section's line in gray, as the
                // full speed is: a reference, not the line charted.
                .chartForegroundStyleScale(domain: Self.series, range: Self.seriesColors)
                .chartSymbolScale(domain: Self.series, range: Self.seriesShapes)
                .chartLegend(position: .bottom, alignment: .leading) { legend }
                .chartLegend(
                    model.coldRuns.isEmpty && model.wholeSongTempos.isEmpty ? .hidden : .visible
                )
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
                if let fullSpeed { LabeledContent(fullSpeedName, value: "\(fullSpeed) BPM") }
            } accessory: {
                // A sheet with a search, not radio buttons: the songs with a
                // line grow with the library. Not a pop-up, which fails the
                // audit. A verb, as a push button's title is; the title
                // already names the song.
                if model.tempoLines.count > 1 {
                    Button("Choose Song or Section…") { isChoosingSong = true }
                }
            }
            if let line = model.tempoLine, let section = choices.first(where: { $0.line == line }),
                section.isSection
            {
                SectionLineNote(
                    section: section.name, song: songName(line.songPath),
                    songHasALine: model.tempoLines.contains(
                        TempoLine(songPath: line.songPath, sectionID: nil))
                ) {
                    model.tempoLine = TempoLine(songPath: line.songPath, sectionID: nil)
                    refresh()
                }
            }
            // Whether a song is ready is the whole song's.
            if let fullSpeed, let line = model.tempoLine, line.sectionID == nil,
                let song = songs.first(where: { $0.relativePath == line.songPath })
            {
                // The status as it is now, which the sidebar can change
                // while Progress shows.
                FullSpeedLine(
                    stage: model.fullSpeedStage(atBPM: fullSpeed), songName: song.name,
                    isMarked: songStatus?.status(of: song)?.canPlay == true
                ) { markAbleToPlay(song) }
            }
        }
        .sheet(isPresented: $isChoosingSong) {
            ChartSongSheet(
                choices: choices, chosen: model.tempoLine,
                coverArt: { path in songs.first { $0.relativePath == path }?.coverArt },
                choose: { line in
                    model.tempoLine = line
                    refresh()
                })
        }
        // A song's sections sharing a name are told apart by where they
        // start, which their song's sections say.
        .task(id: model.tempoLines) { model.readSectionStarts(of: songs) }
    }

    /// The line charted, and behind a section's its whole song's.
    @ChartContentBuilder private var tempoMarks: some ChartContent {
        ForEach(model.wholeSongTempos, id: \.day) { point in
            LineMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", Self.wholeSong))
            PointMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", Self.wholeSong))
                .symbol(by: .value("Run", Self.wholeSong))
                .symbolSize(30)
        }
        ForEach(model.bestTempos, id: \.day) { point in
            LineMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", Self.held))
            PointMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", Self.held))
                .symbol(by: .value("Run", Self.held))
        }
    }

    /// Each day's cold run, beside the line.
    @ChartContentBuilder private var coldRunMarks: some ChartContent {
        ForEach(model.coldRuns, id: \.day) { point in
            PointMark(x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                .foregroundStyle(by: .value("Run", ColdRunKind(point).name))
                .symbol(by: .value("Run", ColdRunKind(point).name))
                // Clean, wider than the line's dot with a gap, so a cold run
                // at the day's held tempo shows around it, not under it; a
                // miss smaller.
                .symbolSize(point.isClean ? 240 : 80)
        }
    }

    /// The full speed, and the day pointed at.
    @ChartContentBuilder private var referenceMarks: some ChartContent {
        if let fullSpeed {
            // Gray, a reference, not a third tempo.
            RuleMark(y: .value("Full speed", fullSpeed))
                .foregroundStyle(Color.gray)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .annotation(position: .top, alignment: .leading) {
                    Text("\(fullSpeedName), \(fullSpeed) BPM").font(.caption)
                }
        }
        if let hovered, let said = describe(hovered) {
            RuleMark(x: .value("Day", hovered, unit: .day))
                .foregroundStyle(.secondary.opacity(0.5))
                // A chart mark keeps its label but not a value
                .accessibilityLabel("Pointed at \(said)")
                .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                    HoverNote(text: said)
                }
        }
    }

    /// The line's name, as the legend says it.
    private static var held: String { "\(AppSettings.rules.cleanToPass) clean in a row" }
    /// Each series by name, its color and its shape.
    private static var series: [String] { [held, wholeSong] + ColdRunKind.allCases.map(\.name) }
    private static var seriesColors: [Color] {
        [Color.accentColor, Color.gray] + ColdRunKind.allCases.map(\.color)
    }
    private static var seriesShapes: [AnyChartSymbolShape] {
        [AnyChartSymbolShape(.circle), AnyChartSymbolShape(.circle)]
            + ColdRunKind.allCases.map(\.shape)
    }
    /// The whole song's line behind a section's, as the legend says it.
    private static let wholeSong = "Whole song"

    /// The dashed line's name: a section has no full speed of its own.
    private var fullSpeedName: String {
        model.tempoLine?.sectionID == nil ? "Full speed" : "Song's full speed"
    }

    /// The chooser's rows, which name the lines as the title does.
    private var choices: [TempoLineChoice] {
        TempoLineChoice.choices(
            for: model.tempoLines, songName: songName, sectionName: sectionName,
            sectionStart: { model.sectionStarts[$0].map(WaveformView.clock) })
    }

    /// The marks' names in the primary color, where the chart's own legend
    /// draws them in a gray too faint at its size; the line, and the kinds
    /// of cold run charted.
    private var legend: some View {
        let charted = Set(model.coldRuns.map(ColdRunKind.init))
        return HStack(spacing: 16) {
            LegendEntry(name: Self.held, symbol: "circle.fill", color: .accentColor)
            if !model.wholeSongTempos.isEmpty {
                LegendEntry(name: Self.wholeSong, symbol: "circle.fill", color: .gray)
            }
            ForEach(ColdRunKind.allCases.filter { charted.contains($0) }, id: \.self) {
                LegendEntry(name: $0.name, symbol: $0.legendSymbol, color: $0.color)
            }
        }
        .font(.callout)
    }

    /// Every day with a point, any series', or a cold run over a loop,
    /// oldest first.
    private var days: [Date] {
        Set(
            model.bestTempos.map(\.day) + model.coldRuns.map(\.day)
                + model.wholeSongTempos.map(\.day) + model.coldRunsOverALoop
        )
        .sorted()
    }

    /// "92 BPM; cold run clean at 80 BPM, with the song's guitar off", or either
    /// alone: `day`'s points; behind a section's, "the whole song at 72
    /// BPM".
    private func values(on day: Date) -> String {
        let held = model.bestTempos.first { $0.day == day }.map { "\($0.bpm) BPM" }
        let cold = model.coldRuns.first { $0.day == day }.map { point in
            "cold run \(point.isClean ? "clean" : "not clean") at \(point.bpm) BPM"
                + (point.guitar == .silent ? ", with the song's guitar off" : "")
        }
        let whole = model.wholeSongTempos.first { $0.day == day }.map {
            "the whole song at \($0.bpm) BPM"
        }
        // Not charted, as a loop isn't the song, but not left unsaid.
        let looped =
            model.coldRunsOverALoop.contains(day) ? "cold run played over part of the song" : nil
        let said = [held, cold, whole, looped].compactMap(\.self).joined(separator: "; ")
        return said.prefix(1).uppercased() + said.dropFirst()
    }

    /// "Dec 3: 92 BPM; cold run clean at 80 BPM", if `day` has a point.
    private func describe(_ day: Date) -> String? {
        guard days.contains(day) else { return nil }
        return "\(day.formatted(.dateTime.month().day())): \(values(on: day))"
    }

    /// What fills an empty chart.
    private var whatFillsIt: String {
        "Play a song, or a section of it, \(AppSettings.rules.cleanToPass) times clean in a row in a session: each day's tempo for it shows here."
    }

    private var title: String {
        let measure = "Best tempo for \(AppSettings.rules.cleanToPass) clean in a row"
        return model.tempoLine.map { "\(measure): \(name($0))" } ?? measure
    }

    /// Moves `song` to Able to Play, as its menu in the sidebar does,
    /// unless it can play already: Mastered stays Mastered.
    private func markAbleToPlay(_ song: Song) {
        guard songStatus?.status(of: song)?.canPlay != true else { return }
        songStatus?.set(.ableToPlay, for: song)
    }

    /// The song's own tempo: the goal.
    private var fullSpeed: Int? {
        songs.first { $0.relativePath == model.tempoLine?.songPath }?.info.fullSpeedBPM
    }

    /// "Morning Light", or for a section's line "Morning Light – Chorus":
    /// not a comma, which a song's name may hold.
    private func name(_ line: TempoLine) -> String {
        let song = songName(line.songPath)
        guard line.sectionID != nil else { return song }
        let section = choices.first { $0.line == line }?.name ?? sectionName(line)
        return "\(song) – \(section)"
    }

    private func sectionName(_ line: TempoLine) -> String {
        model.sectionNames[line] ?? ""
    }

    private func songName(_ path: String) -> String {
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
        case .withTheGuitarOff: "Clean cold run, song's guitar off"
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
    model.tempoLine = TempoLine(songPath: PreviewLibrary.longTitleSong.relativePath, sectionID: nil)
    model.refresh(for: library.person)
    return BestTempoChart(model: model, songs: PreviewLibrary.songs) {
        model.refresh(for: library.person)
    }
    .frame(width: 812)
    .padding()
}

#Preview("A section's line") {
    // The song held at 80, then its chorus looped alone, climbing to 76
    let library = PreviewLibrary.empty()
    let song = PreviewLibrary.typicalSong
    let chorus = RepCoverage.section(id: "chorus", name: "Chorus")
    library.practice(
        .song, minutes: 10, on: song, at: .now.addingTimeInterval(-4 * 86_400), cleanReps: 5,
        tempoBPM: 80)
    for daysAgo in [3, 2, 1] {
        library.practice(
            .song, minutes: 10, on: song, at: .now.addingTimeInterval(Double(-daysAgo) * 86_400),
            cleanReps: 5, tempoBPM: 76 - daysAgo * 4, covering: chorus)
    }
    let model = ProgressModel.preview(library)
    model.tempoLine = TempoLine(songPath: song.relativePath, sectionID: "chorus")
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
    // Morning Light as if its full speed were 72, which its 75 has held,
    // the day of its last cold run with the guitar off
    fullSpeedPreview(72)
}

#Preview("Full speed, and two cold runs with the guitar off after") {
    // As if its full speed were 66, held 9 days ago: the cold runs with
    // the guitar off 4 days ago and yesterday, at 71 and 75, came after
    fullSpeedPreview(66)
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
    model.tempoLine = TempoLine(
        songPath: PreviewLibrary.lessFamiliarSong.relativePath, sectionID: nil)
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
