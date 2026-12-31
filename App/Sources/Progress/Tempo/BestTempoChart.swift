import Charts
import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI

/// A song's fastest 5 clean runs in a row, day by day, held at the
/// slowest of the 5, against its full speed (docs/design.md, *Progress*:
/// the tempo line, with the goal line): the coach's own measure, which
/// one lucky run would overstate, so a day's fastest clean run alone is
/// said on hover and in its values, not drawn. Each day's cold run is a
/// point beside it, where
/// the song stood before warming up: a ring when clean, a square when
/// clean with the guitar off, a small gray cross when not. With several
/// lines, Choose Song or Section… beside the title picks one, a song's or
/// one of its sections', since tempos of different songs or sections
/// don't compare. Behind a section's line, its song's own in gray, so the
/// gap between them shows; under a song's, its sections at their latest
/// tempo, each charting its own.
struct BestTempoChart: View {
    @Bindable var model: ProgressModel
    /// The library's songs, for full speeds and cover art.
    let songs: [Song]
    /// What each song is called, listed or gone from the library.
    let names: SongNames
    /// Reads the model again after another song is chosen.
    let refresh: () -> Void
    @Environment(SongStatusModel.self) private var songStatus: SongStatusModel?
    @State private var hovered: Date?
    @State private var isChoosingSong = false

    /// The chart of `model`'s line; `pointedAt`, a day already pointed
    /// at, as a preview shows its note.
    init(
        model: ProgressModel, songs: [Song], names: SongNames, pointedAt: Date? = nil,
        refresh: @escaping () -> Void
    ) {
        self.model = model
        self.songs = songs
        self.names = names
        self.refresh = refresh
        _hovered = State(initialValue: pointedAt)
    }

    var body: some View {
        ChartCard(
            title: title, about: about,
            whatFillsIt: model.tempo.heldEachDay.isEmpty ? whatFillsIt : nil
        ) {
            chart
        } values: {
            ForEach(days, id: \.self) { day in
                LabeledContent(
                    day.formatted(.dateTime.weekday(.wide).month().day()),
                    value: tempoDay(on: day).said)
            }
            if let fullSpeed {
                LabeledContent(fullSpeedName, value: fullSpeedCertainty.said(fullSpeed))
            }
        } accessory: {
            // A sheet with a search, not radio buttons: the songs with a
            // line grow with the library. Not a pop-up, which fails the
            // audit. A verb, as a push button's title is; the title
            // already names the song.
            if model.tempo.lines.count > 1 {
                Button("Choose Song or Section…") { isChoosingSong = true }
            }
        } footer: {
            footer
        }
        .sheet(isPresented: $isChoosingSong) {
            ChartSongSheet(
                choices: choices, chosen: model.tempo.line,
                coverArt: { song in songs.first { $0.id == song }?.coverArt },
                choose: show)
        }
        // A song's sections sharing a name are told apart by where they
        // start, and a section's note steps out through those it lies
        // in: their song's sections say both.
        .task(id: model.tempo.lines) { model.readSongSections() }
    }

    /// The plot, then its legend under it, outside the plot's height: one
    /// entry a line in a narrow window took the plot down to a strip.
    private var chart: some View {
        VStack(alignment: .leading, spacing: 8) {
            plot
            if !model.tempo.coldRuns.isEmpty || !model.tempo.wholeSongHeldEachDay.isEmpty
                || fullSpeed != nil
            {
                legend
            }
        }
    }

    private var plot: some View {
        Chart {
            TempoMarks(
                heldEachDay: model.tempo.heldEachDay,
                wholeSongHeldEachDay: model.tempo.wholeSongHeldEachDay,
                coldRuns: model.tempo.coldRuns, fullSpeed: fullSpeed.map { ($0, fullSpeedName) },
                ableToPlayDay: model.tempo.ableToPlayDay,
                pointedAt: hovered.flatMap { day in describe(day).map { (day, $0) } })
        }
        .chartForegroundStyleScale(domain: TempoSeries.names, range: TempoSeries.colors)
        .chartSymbolScale(domain: TempoSeries.names, range: TempoSeries.shapes)
        .chartLegend(.hidden)
        // Along the axis, not above it, where the Able to Play line's name
        // sat on it.
        .chartYAxisLabel("Tempo (BPM)", position: .trailing, alignment: .center)
        // From near the slowest or most of full speed, not zero, which
        // flattened a climb from 55 to 76, to a little above the fastest.
        .chartYScale(domain: axis)
        .dayAxis(model.dayAxis(for: days))
        .dayHover(days, selected: $hovered)
        .frame(height: 136)
    }

    /// Under the chart: a section's note, the whole song's step to full
    /// speed, and its sections.
    @ViewBuilder private var footer: some View {
        if let line = model.tempo.line, let section = choices.first(where: { $0.line == line }),
            section.isSection
        {
            SectionLineNote(
                section: section.name, song: songName(line.song),
                wayOut: model.waysOut[line],
                songHasALine: model.tempo.lines.contains(
                    TempoLine(song: line.song, sectionID: nil)),
                holdsFullSpeed: fullSpeed.map { model.holdsFullSpeed(line, fullSpeedBPM: $0) }
                    ?? false
            ) {
                show(TempoLine(song: line.song, sectionID: nil))
            }
        }
        // Whether a song is ready is the whole song's.
        if let line = model.tempo.line, line.sectionID == nil,
            let song = songs.first(where: { $0.id == line.song })
        {
            if let fullSpeed {
                // The status as it is now, which the sidebar can change
                // while Progress shows.
                FullSpeedLine(
                    stage: model.fullSpeedStage(atBPM: fullSpeed), songName: song.name,
                    isMarked: songStatus?.status(of: song)?.canPlay == true
                ) { markAbleToPlay(song) }
            }
            SongSectionTempos(
                song: song.name, sections: sectionRows,
                laterHeldSectionName: model.tempo.laterHeldSectionName,
                chart: show)
        }
    }

    /// The marks' names in the primary color, where the chart's own legend
    /// draws them in a gray too faint at its size; the line, the other
    /// kinds of point charted, and the full speed with its tempo, each
    /// drawn as the chart draws it. On a line where they fit, else one a
    /// line, where a narrow window wrapped each name in a column of its
    /// own.
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { legendEntries }
            VStack(alignment: .leading, spacing: 4) { legendEntries }
        }
        .font(.callout)
    }

    @ViewBuilder private var legendEntries: some View {
        let charted = Set(model.tempo.coldRuns.map(ColdRunKind.init))
        LegendEntry(name: TempoSeries.held, symbol: "circle.fill", color: .chartSeries)
            .fixedSize()
        if !model.tempo.wholeSongHeldEachDay.isEmpty {
            LegendEntry(name: TempoSeries.wholeSong, symbol: "circle.fill", color: .gray)
                .fixedSize()
        }
        ForEach(ColdRunKind.allCases.filter { charted.contains($0) }, id: \.self) {
            LegendEntry(name: $0.name, mark: $0.legendMark, color: $0.color).fixedSize()
        }
        if let fullSpeed {
            LegendEntry(
                name: "\(fullSpeedName), \(fullSpeedCertainty.said(fullSpeed))",
                mark: .dashedRule, color: .gray
            )
            .fixedSize()
        }
    }

    /// Each day's fastest clean run alone, where it was faster than the
    /// line, for the days hovered and listed: not drawn, as one run says
    /// less than the line.
    private var fastest: [DayTempo] {
        let held = Dictionary(
            model.tempo.heldEachDay.map { ($0.day, $0.bpm) },
            uniquingKeysWith: { first, _ in first })
        return model.tempo.fastestRuns.filter { $0.bpm > held[$0.day] ?? 0 }
    }

    /// The tempo axis, from every point charted and the full speed.
    private var axis: ClosedRange<Int> {
        let bpms =
            (model.tempo.heldEachDay + model.tempo.wholeSongHeldEachDay).map(\.bpm)
            + model.tempo.coldRuns.map(\.bpm)
        // Never drawn without a point: the card says what fills it then.
        return TempoAxis.domain(bpms: bpms, fullSpeedBPM: fullSpeed) ?? 0...100
    }

    /// Every day with a point, any series', or a cold run over a loop,
    /// oldest first.
    private var days: [Date] {
        Set(
            (model.tempo.heldEachDay + fastest + model.tempo.wholeSongHeldEachDay).map(\.day)
                + model.tempo.coldRuns.map(\.day) + model.tempo.coldRunsOverALoop
        )
        .sorted()
    }

    /// `day`'s numbers, each named.
    private func tempoDay(on day: Date) -> TempoDay {
        let line: TempoDay.Line =
            model.tempo.line?.sectionID == nil
            ? .wholeSong(coldRun: coldRun(on: day))
            : .section(wholeSongBPM: model.tempo.wholeSongHeldEachDay.first { $0.day == day }?.bpm)
        return TempoDay(
            inARow: PracticeRules().cleanToPass,
            heldBPM: model.tempo.heldEachDay.first { $0.day == day }?.bpm,
            fastestBPM: model.tempo.fastestRuns.first { $0.day == day }?.bpm, line: line,
            fullSpeedBPM: fullSpeed)
    }

    /// The whole song's cold run on `day`: charted, played over part of
    /// the song, which isn't charted but not left unsaid, or none.
    private func coldRun(on day: Date) -> TempoDay.ColdRunPlayed {
        if let point = model.tempo.coldRuns.first(where: { $0.day == day }) {
            return .played(point)
        }
        return model.tempo.coldRunsOverALoop.contains(day) ? .overPartOfTheSong : .none
    }

    /// "Dec 3: 5 clean runs in a row at 92 BPM; cold run clean at 80 BPM",
    /// if `day` has a point.
    private func describe(_ day: Date) -> String? {
        guard days.contains(day) else { return nil }
        return "\(day.formatted(.dateTime.month().day())): \(tempoDay(on: day).said)"
    }

    /// The fastest clean runs in a row, not a tempo to play at, which "Best
    /// tempo" could be read as.
    private var title: String {
        let measure = "Fastest \(PracticeRules().cleanToPass) clean runs in a row"
        return model.tempo.line.map { "\(measure): \(name($0))" } ?? measure
    }

    /// What the line plots, which an experienced player could take for a
    /// speed trainer's top step, and what BPM is.
    private var about: String {
        let inARow = PracticeRules().cleanToPass
        return
            "Each day, the tempo you held for \(inARow) clean runs in a row (if it rose during them, the slowest counts), in BPM (beats per minute)."
    }

    /// What fills an empty chart, or, for someone who has practiced, that
    /// the range had none.
    private var whatFillsIt: String {
        let inARow = PracticeRules().cleanToPass
        return model.emptyRange(
            "No song or section held \(inARow) clean in a row",
            toStart:
                "Play a song, or a section of it, \(inARow) times clean in a row in a session: each day's tempo for it shows here."
        )
    }

    /// Charts `line`.
    private func show(_ line: TempoLine) {
        model.chart(line)
    }

    /// Moves `song` to Able to Play, as its menu in the sidebar does,
    /// unless it can play already: Mastered stays Mastered. Read again,
    /// so the chart marks the day.
    private func markAbleToPlay(_ song: Song) {
        guard songStatus?.status(of: song)?.canPlay != true else { return }
        songStatus?.set(.ableToPlay, for: song)
        refresh()
    }

    /// The song's own tempo: the goal.
    private var fullSpeed: Int? { chartedSong?.tempo.fullSpeedBPM }

    /// Whether the song's own tempo is known, or only estimated, which the
    /// legend says "about", as the session does.
    private var fullSpeedCertainty: TempoCertainty {
        chartedSong?.tempo.isConfirmed == false ? .estimated : .known
    }

    /// The song charted.
    private var chartedSong: Song? {
        songs.first { $0.id == model.tempo.line?.song }
    }

    /// The dashed line's name: a section has no full speed of its own.
    private var fullSpeedName: String {
        model.tempo.line?.sectionID == nil ? "Full speed" : "Song's full speed"
    }

    /// The chooser's rows, which name the lines as the title does.
    private var choices: [TempoLineChoice] {
        TempoLineChoice.choices(
            for: model.tempo.lines, songName: songName, sectionName: sectionName,
            sectionStart: { model.sectionStarts[$0].map(WaveformView.clock) })
    }

    /// The charted song's sections, named as the chooser names them.
    private var sectionRows: [SongSectionTempos.Row] {
        model.tempo.songSections.map { latest in
            SongSectionTempos.Row(
                line: latest.line,
                name: choices.first { $0.line == latest.line }?.name ?? sectionName(latest.line),
                bpm: latest.bpm)
        }
    }

    /// "Morning Light", or for a section's line "Morning Light – Chorus":
    /// not a comma, which a song's name may hold.
    private func name(_ line: TempoLine) -> String {
        let song = songName(line.song)
        guard line.sectionID != nil else { return song }
        let section = choices.first { $0.line == line }?.name ?? sectionName(line)
        return "\(song) – \(section)"
    }

    private func sectionName(_ line: TempoLine) -> String {
        model.tempo.sectionNames[line] ?? ""
    }

    private func songName(_ song: SongID) -> String {
        names[song]
    }
}

#Preview("Three songs with tempos") {
    let library = PreviewLibrary.practiced()
    return ProgressPreview(library) { model in
        BestTempoChart(model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names) {
            model.refresh()
        }
    }
    .frame(width: 812)
    .padding()
}

// The legend one entry a line, where on one line each name wrapped in a
// column of its own: the page at its least, 520 points less its margins.
#Preview("In the narrowest window") {
    let library = PreviewLibrary.practiced()
    return ProgressPreview(library) { model in
        BestTempoChart(model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names) {
            model.refresh()
        }
    }
    .frame(width: 472)
    .padding()
}

#Preview("A long song title") {
    let library = PreviewLibrary.practiced()
    return ProgressPreview(
        library,
        charting: TempoLine(song: PreviewLibrary.longTitleSong.id, sectionID: nil)
    ) { model in
        BestTempoChart(model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names) {
            model.refresh()
        }
    }
    .frame(width: 812)
    .padding()
}

#Preview("A section's line") {
    // The song held at 80, then its chorus looped alone, climbing to 76
    let library = PreviewLibrary.empty()
    let song = PreviewLibrary.typicalSong
    let chorus = RepCoverage.section(id: .chorus, name: "Chorus")
    library.practice(
        .song, minutes: 10, on: song, at: .now.addingTimeInterval(-4 * 86_400), cleanReps: 5,
        tempoBPM: 80)
    for daysAgo in [3, 2, 1] {
        library.practice(
            .song, minutes: 10, on: song, at: .now.addingTimeInterval(Double(-daysAgo) * 86_400),
            cleanReps: 5, tempoBPM: 76 - daysAgo * 4, covering: chorus)
    }
    return ProgressPreview(
        library, charting: TempoLine(song: song.id, sectionID: .chorus)
    ) { model in
        BestTempoChart(model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names) {
            model.refresh()
        }
    }
    .frame(width: 812)
    .padding()
}

#Preview("A song whose chorus moved since") {
    // The song held at 70, then its chorus looped alone on later days,
    // climbing past it: the song's line stays still, and says why
    let library = PreviewLibrary.empty()
    let song = PreviewLibrary.typicalSong
    let chorus = RepCoverage.section(id: .chorus, name: "Chorus")
    let verse = RepCoverage.section(id: .verse, name: "Verse")
    library.practice(
        .song, minutes: 10, on: song, at: .now.addingTimeInterval(-5 * 86_400), cleanReps: 5,
        tempoBPM: 70)
    library.practice(
        .song, minutes: 10, on: song, at: .now.addingTimeInterval(-4 * 86_400), cleanReps: 5,
        tempoBPM: 66, covering: verse)
    for daysAgo in [3, 2, 1] {
        library.practice(
            .song, minutes: 10, on: song, at: .now.addingTimeInterval(Double(-daysAgo) * 86_400),
            cleanReps: 5, tempoBPM: 82 - daysAgo * 3, covering: chorus)
    }
    return ProgressPreview(
        library, charting: TempoLine(song: song.id, sectionID: nil)
    ) { model in
        BestTempoChart(model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names) {
            model.refresh()
        }
    }
    .frame(width: 812)
    .padding()
}

#Preview("A section at full speed") {
    // The chorus looped alone up to the song's own 92
    let library = PreviewLibrary.empty()
    let song = PreviewLibrary.typicalSong
    let chorus = RepCoverage.section(id: .chorus, name: "Chorus")
    for daysAgo in [3, 2, 1] {
        library.practice(
            .song, minutes: 10, on: song, at: .now.addingTimeInterval(Double(-daysAgo) * 86_400),
            cleanReps: 5, tempoBPM: 95 - daysAgo * 3, covering: chorus)
    }
    return ProgressPreview(
        library, charting: TempoLine(song: song.id, sectionID: .chorus)
    ) { model in
        BestTempoChart(model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names) {
            model.refresh()
        }
    }
    .frame(width: 812)
    .padding()
}

/// A song held at its full speed on the range's first day and today,
/// slower between, so a note pointing at either end sits at the plot's
/// top corner.
@MainActor
private func fullSpeedAtBothEnds(pointedAt: (_ first: Date, _ today: Date) -> Date) -> some View {
    let library = PreviewLibrary.empty()
    let song = PreviewLibrary.typicalSong
    let today = Calendar.current.startOfDay(for: .now)
    let first = Calendar.current.date(byAdding: .day, value: -29, to: today) ?? today
    for (daysAgo, bpm) in [(29, 92), (20, 80), (10, 84), (0, 92)] {
        library.practice(
            .song, minutes: 10, on: song, at: .now.addingTimeInterval(Double(-daysAgo) * 86_400),
            cleanReps: 5, tempoBPM: bpm)
    }
    let pointed = pointedAt(first, today)
    return ProgressPreview(library, charting: TempoLine(song: song.id, sectionID: nil)) { model in
        BestTempoChart(
            model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names,
            pointedAt: pointed
        ) { model.refresh() }
    }
    .frame(width: 812)
    .padding()
}

#Preview("Pointed at the first day, at full speed") {
    fullSpeedAtBothEnds { first, _ in first }
}

#Preview("Pointed at today, at full speed") {
    fullSpeedAtBothEnds { _, today in today }
}

#Preview("Marked Able to Play") {
    // Harbor Road, marked Able to Play today, its days before it
    let library = PreviewLibrary.practiced()
    return ProgressPreview(
        library,
        charting: TempoLine(song: PreviewLibrary.typicalSong.id, sectionID: nil)
    ) { model in
        BestTempoChart(model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names) {
            model.refresh()
        }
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
    return ProgressPreview(library) { model in
        BestTempoChart(model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names) {
            model.refresh()
        }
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
    let library = PreviewLibrary.practiced(asIf: PreviewLibrary.lessFamiliarSong, wereAt: bpm)
    let reached = PreviewLibrary.songs.map { song in
        song.id != PreviewLibrary.lessFamiliarSong.id
            ? song
            : song.setting(\.tempo, to: SongTempo(foundBPM: bpm))
    }
    return ProgressPreview(
        library,
        charting: TempoLine(song: PreviewLibrary.lessFamiliarSong.id, sectionID: nil)
    ) { model in
        BestTempoChart(model: model, songs: reached, names: PreviewLibrary.names) {
            model.refresh()
        }
    }
    .frame(width: 812)
    .padding()
}

#Preview("No tempos yet") {
    let library = PreviewLibrary.empty()
    return ProgressPreview(library) { model in
        BestTempoChart(model: model, songs: PreviewLibrary.songs, names: PreviewLibrary.names) {
            model.refresh()
        }
    }
    .frame(width: 812)
    .padding()
}
