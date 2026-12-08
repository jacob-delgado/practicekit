import Charts
import Journal
import Library
import SwiftUI

/// A song's best tempo for 5 clean in a row, day by day, against its full
/// speed (docs/design.md, *Progress*: the tempo line, with the goal line):
/// the coach's own measure, which one lucky run would overstate. With
/// several songs, a menu picks one, since tempos of different songs don't
/// compare.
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
            if model.tempoSongs.count > 1 {
                // A sheet with a search, not radio buttons: the songs with a
                // line grow with the library. Not a pop-up, which fails the
                // audit.
                HStack {
                    Text("Song")
                    Button("\(model.tempoSong.map(name) ?? "None")…") { isChoosingSong = true }
                        .accessibilityLabel("Song to chart: \(model.tempoSong.map(name) ?? "none")")
                }
            }
            ChartCard(title: title, isEmpty: model.bestTempos.isEmpty) {
                Chart {
                    ForEach(model.bestTempos, id: \.day) { point in
                        LineMark(
                            x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                        PointMark(
                            x: .value("Day", point.day, unit: .day), y: .value("BPM", point.bpm))
                    }
                    if let fullSpeed {
                        RuleMark(y: .value("Full speed", fullSpeed))
                            .foregroundStyle(.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("Full speed").font(.caption)
                            }
                    }
                    if let point = model.bestTempos.first(where: { $0.day == hovered }) {
                        RuleMark(x: .value("Day", point.day, unit: .day))
                            .foregroundStyle(.secondary.opacity(0.5))
                            // A chart mark keeps its label but not a value
                            .accessibilityLabel("Pointed at \(Self.describe(point))")
                            .annotation(
                                position: .top, overflowResolution: .init(x: .fit, y: .disabled)
                            ) {
                                HoverNote(text: Self.describe(point))
                            }
                    }
                }
                .chartYAxisLabel("BPM")
                .dayHover(model.bestTempos.map(\.day), selected: $hovered)
                .frame(height: 160)
            } values: {
                ForEach(model.bestTempos, id: \.day) { point in
                    LabeledContent(
                        point.day.formatted(.dateTime.weekday(.wide).month().day()),
                        value: "\(point.bpm) BPM")
                }
                if let fullSpeed { LabeledContent("Full speed", value: "\(fullSpeed) BPM") }
            }
        }
        .sheet(isPresented: $isChoosingSong) {
            ChartSongSheet(paths: model.tempoSongs, chosen: model.tempoSong, name: name) {
                model.tempoSong = $0
                refresh()
            }
        }
    }

    /// "Dec 3: 92 BPM".
    private static func describe(_ point: DayTempo) -> String {
        "\(point.day.formatted(.dateTime.month().day())): \(point.bpm) BPM"
    }

    private var title: String {
        let measure = "Best tempo for \(AppSettings.rules.cleanToPass) clean in a row"
        return model.tempoSong.map { "\(measure): \(name($0))" } ?? measure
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

/// The songs with a tempo line, to chart one: a search above the list, as
/// the songs grow with the library. The list holds the focus, so arrows
/// move through it and Return chooses; the search is a click away.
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
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Done") {
                    if let selection, shown.contains(selection) { choose(selection) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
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
