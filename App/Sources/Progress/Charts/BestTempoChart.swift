import Charts
import Journal
import Library
import SwiftUI

/// A song's best clean tempo, day by day, against its full speed
/// (docs/design.md, *Progress*: best clean tempo over time with the goal
/// line). With several songs, a menu picks one, since tempos of different
/// songs don't compare.
struct BestTempoChart: View {
    @Bindable var model: ProgressModel
    /// The library's songs, for names and full speeds.
    let songs: [Song]
    /// Reads the model again after another song is chosen.
    let refresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.tempoSongs.count > 1 {
                Picker("Song", selection: $model.tempoSong) {
                    ForEach(model.tempoSongs, id: \.self) { Text(name($0)).tag(Optional($0)) }
                }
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
                                Text("Full speed").font(.caption).foregroundStyle(.secondary)
                            }
                    }
                }
                .chartYAxisLabel("BPM")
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

    private var title: String {
        model.tempoSong.map { "Best clean tempo: \(name($0))" } ?? "Best clean tempo"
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
