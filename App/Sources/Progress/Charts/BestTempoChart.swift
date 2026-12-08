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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.tempoSongs.count > 1 {
                // Radio buttons: a pop-up fails the audit, and the songs
                // practiced are few.
                Picker("Song", selection: $model.tempoSong) {
                    ForEach(model.tempoSongs, id: \.self) { Text(name($0)).tag(Optional($0)) }
                }
                .pickerStyle(.radioGroup)
                .fixedSize()
                .onChange(of: model.tempoSong) { refresh() }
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
