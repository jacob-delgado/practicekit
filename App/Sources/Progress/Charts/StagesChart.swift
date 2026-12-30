import Charts
import Journal
import SwiftUI

/// Songs and scales by stage (docs/design.md, *Progress*), each its own
/// small bar chart, since songs and scales move through different stages.
struct StagesChart: View {
    let songs: [(SongProgress.Status, Int)]
    let scales: [ProgressModel.Stage]

    var body: some View {
        ChartCard(
            title: "Songs and scales by stage",
            whatFillsIt: songs.isEmpty && scales.isEmpty
                ? "Give a song a status from its menu in the sidebar, or start a scale: your songs and scales show here by stage."
                : nil
        ) {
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

    /// The largest count of either chart: both draw against it, so equal
    /// bars are equal counts.
    private var largest: Int {
        max(songs.map(\.1).max() ?? 0, scales.map(\.count).max() ?? 0, 1)
    }

    /// Each stage's name just above its bar: as axis labels, the names
    /// sat at the top of each row and the bars at its foot, nearer the
    /// next row's name, so a bar read as the stage below its own.
    private func bars(_ stages: [(String, Int)]) -> some View {
        Chart(stages, id: \.0) { name, count in
            BarMark(x: .value("Count", count), y: .value("Stage", name), height: .fixed(10))
                .foregroundStyle(.chartSeries)
                .annotation(position: .top, alignment: .leading, spacing: 2) {
                    Text(name).font(.caption)
                }
                .annotation(position: .trailing) {
                    Text("\(count)").font(.caption)
                }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        // Room for the longest bar's count, and above it for the first name.
        .chartXScale(domain: 0...largest, range: .plotDimension(endPadding: 24))
        .frame(height: CGFloat(stages.count) * 34)
        .padding(.top, 4)
    }
}

#Preview("Songs and scales") {
    StagesChart(
        songs: [(.wantToLearn, 3), (.workingOn, 2), (.ableToPlay, 4), (.fullyLearned, 1)],
        scales: [
            ProgressModel.Stage(name: "Not Started", count: 9),
            ProgressModel.Stage(name: "Started", count: 2),
            ProgressModel.Stage(name: "Passed", count: 3),
            ProgressModel.Stage(name: "Passed Again Later", count: 1),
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
