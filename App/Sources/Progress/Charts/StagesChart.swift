import Charts
import Journal
import SwiftUI

/// Songs and scales by stage (docs/design.md, *Progress*), each its own
/// small bar chart, since songs and scales move through different stages.
struct StagesChart: View {
    let songs: [(SongProgress.Status, Int)]
    let scales: [ProgressModel.Stage]

    var body: some View {
        ChartCard(title: "Songs and scales by stage", isEmpty: songs.isEmpty && scales.isEmpty) {
            VStack(alignment: .leading, spacing: 12) {
                if !songs.isEmpty {
                    Text("Songs").font(.subheadline.weight(.medium))
                    bars(songs.map { (SongStatusModel.title($0.0), $0.1) })
                }
                if !scales.isEmpty {
                    Text("Scales").font(.subheadline.weight(.medium))
                    bars(scales.map { ($0.name, $0.count) })
                }
            }
        } values: {
            ForEach(songs, id: \.0) { status, count in
                Text("Songs, \(SongStatusModel.title(status)): \(count)")
            }
            ForEach(scales) { stage in Text("Scales, \(stage.name): \(stage.count)") }
        }
    }

    private func bars(_ stages: [(String, Int)]) -> some View {
        Chart(stages, id: \.0) { name, count in
            BarMark(x: .value("Count", count), y: .value("Stage", name))
                .annotation(position: .trailing) {
                    Text("\(count)").font(.caption).foregroundStyle(.secondary)
                }
        }
        .chartXAxis(.hidden)
        .frame(height: CGFloat(stages.count) * 24)
    }
}

#Preview("Songs and scales") {
    StagesChart(
        songs: [(.wantToLearn, 3), (.workingOn, 2), (.ableToPlay, 4), (.fullyLearned, 1)],
        scales: [
            ProgressModel.Stage(name: "Not Started", count: 9),
            ProgressModel.Stage(name: "Started", count: 2),
            ProgressModel.Stage(name: "Passed", count: 3),
            ProgressModel.Stage(name: "Reviewed", count: 1),
        ]
    )
    .frame(width: 812)
    .padding()
}

#Preview("Songs only") {
    StagesChart(songs: [(.workingOn, 1), (.ableToPlay, 2)], scales: [])
        .frame(width: 812)
        .padding()
}

#Preview("Nothing yet") {
    StagesChart(songs: [], scales: [])
        .frame(width: 812)
        .padding()
}
