import Foundation
import Pipeline
import SwiftUI

/// What an export came to, on its sheet: what it made, each song that
/// failed, each made without something it has, and for many songs, the
/// copy of their mixes into one folder.
struct ExportFinishedView: View {
    let report: ExportReport
    let mixes: ExportRun.Mixes

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(report.summary)
                problems(report.problems)
                // By place, not text: two songs of one name say the same.
                ForEach(Array(report.notes.enumerated()), id: \.offset) { _, note in
                    TintedIconLabel.notice(note)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if case .ofSongs(let copy) = mixes {
                    copied(copy).padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Each of `problems`, by its place, not its text: two songs of one
    /// name can fail alike.
    private func problems(_ problems: [String]) -> some View {
        ForEach(Array(problems.enumerated()), id: \.offset) { _, problem in
            TintedIconLabel.problem(problem)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A many-song export's mixes, each song's in its own folder in the
    /// library: what Copy Mixes To… does with them, then the copy going
    /// or what it came to.
    @ViewBuilder
    private func copied(_ copy: MixesCopy.State) -> some View {
        switch copy {
        case .notCopied:
            Text(
                "Each song's mixes are in its own folder in your library. To send them on, "
                    + "Copy Mixes To… puts them together in a folder you choose."
            )
            .fixedSize(horizontal: false, vertical: true)
        case .copying(let progress):
            copyProgress(
                progress,
                saying: progress.total > 0
                    ? "Copying the mixes of \(progress.song)…" : "Copying the mixes…")
        case .stopping(let progress):
            copyProgress(progress, saying: "Stopping after copying this mix…")
        case .copied(let report):
            Text(report.summary)
                .fixedSize(horizontal: false, vertical: true)
            problems(report.problems)
        }
    }

    private func copyProgress(_ progress: MixesCopy.Progress, saying what: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(what)
                .fixedSize(horizontal: false, vertical: true)
            if progress.total > 0 {
                ProgressView(value: Double(progress.copied), total: Double(progress.total)) {
                    Text(progress.counted)
                }
            } else {
                ProgressView().controlSize(.small).accessibilityLabel("Copying")
            }
        }
    }
}

#Preview("Many songs exported, their mixes not copied yet") {
    ExportFinishedView(report: .made(112), mixes: .ofSongs(.notCopied))
        .frame(width: 400, height: 300)
        .padding()
}

#Preview("One song exported, its cover left out") {
    var report = ExportReport.made(8)
    report.add(coverLeftOutOf: PreviewLibrary.typicalSong.name, because: .notAPicture)
    return ExportFinishedView(
        report: report, mixes: .inFolder(URL(filePath: "/Users/someone/Music/PracticeKit"))
    )
    .frame(width: 400, height: 300)
    .padding()
}

#Preview("One song's mixes given its new artwork") {
    var report = ExportReport()
    report.add(filesGivenArtwork: 12)
    return ExportFinishedView(
        report: report, mixes: .inFolder(URL(filePath: "/Users/someone/Music/PracticeKit"))
    )
    .frame(width: 400, height: 300)
    .padding()
}

#Preview("Copying many songs' mixes") {
    ExportFinishedView(
        report: .made(112),
        mixes: .ofSongs(
            .copying(.init(song: PreviewLibrary.typicalSong.name, copied: 21, total: 112)))
    )
    .frame(width: 400, height: 300)
    .padding()
}

#Preview("Many songs' mixes copied, one song's folder locked") {
    let chosen = URL(filePath: "/Users/someone/Desktop/Practice Mixes")
    let locked = MixesCopy.explanation(
        of: CocoaError(.fileWriteNoPermission), for: PreviewLibrary.typicalSong.name, in: chosen)
    ExportFinishedView(
        report: .made(112),
        mixes: .ofSongs(.copied(.init(into: chosen, copied: 104, of: 112, problems: [locked])))
    )
    .frame(width: 400, height: 300)
    .padding()
}

#Preview("Many songs' mixes copied, files of their names kept in three songs") {
    ExportFinishedView(
        report: .made(112),
        mixes: .ofSongs(
            .copied(
                .init(
                    into: URL(filePath: "/Users/someone/Desktop/Practice Mixes"), copied: 112,
                    of: 112, keptBeside: 3, in: ["Harbor Road", "Morning Light", "Night Drive"])))
    )
    .frame(width: 400, height: 300)
    .padding()
}

extension ExportReport {
    /// A report of `count` mixes made, for previews.
    fileprivate static func made(_ count: Int) -> ExportReport {
        var report = ExportReport()
        report.add(filesMade: count)
        return report
    }
}
