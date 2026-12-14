import AppKit
import Audio
import Library
import Pipeline
import SwiftUI

/// The Export Practice Mixes sheet: what to export and how, then progress.
struct ExportSheet: View {
    @Bindable var model: ExportModel
    let selected: Song?
    let songs: [Song]
    /// Closes the sheet to import songs, offered when none can play;
    /// nil offers nothing.
    var importSongs: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Export Practice Mixes").font(.title2.bold())
            switch model.run.mode {
            case .choosing: choices
            case .exporting(let progress): progressView(progress)
            case .stopping(let progress): progressView(progress, stopping: true)
            case .finished(let report, _): finished(report)
            }
            buttons
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            if selected == nil { model.scope = .library }
        }
        .task(id: Choices(model: model, selected: selected, songs: songs)) {
            await model.countFiles(selected: selected, all: songs)
        }
    }

    /// What the count of mixes depends on, which counts again as it changes.
    private struct Choices: Equatable {
        let scope: ExportModel.Scope
        let format: AudioFileFormat
        let makesSlowerCopies: Bool
        let replacesExisting: Bool
        let selected: Song.ID?
        let songs: [Song.ID]

        @MainActor
        init(model: ExportModel, selected: Song?, songs: [Song]) {
            scope = model.scope
            format = model.format
            makesSlowerCopies = model.makesSlowerCopies
            replacesExisting = model.replacesExisting
            self.selected = selected?.id
            self.songs = songs.map(\.id)
        }
    }

    private var choices: some View {
        Form {
            Picker("Songs", selection: $model.scope) {
                // Dimmed, not hidden, with no song chosen: the choice is
                // there once one is.
                Text(selected.map { "\($0.name)" } ?? "This song").tag(ExportModel.Scope.song)
                    .selectionDisabled(selected == nil)
                Text("All songs").tag(ExportModel.Scope.library)
            }
            .pickerStyle(.radioGroup)
            Picker("Format", selection: $model.format) {
                Text("AAC (small, plays almost anywhere)").tag(AudioFileFormat.aac)
                Text("Apple Lossless").tag(AudioFileFormat.alac)
                Text("FLAC").tag(AudioFileFormat.flac)
                Text("WAV").tag(AudioFileFormat.wav)
                if MP3Encoder.isAvailable {
                    Text("MP3").tag(AudioFileFormat.mp3)
                }
            }
            .pickerStyle(.radioGroup)
            Toggle("Also make the first four mixes at 75% speed", isOn: $model.makesSlowerCopies)
            Toggle("Make every mix equally loud", isOn: $model.matchesLoudness)
            Toggle("Make mixes again that already exist", isOn: $model.replacesExisting)
            Text(model.plan?.sentence ?? "Counting the mixes to make…")
                .fixedSize(horizontal: false, vertical: true)
            if let fileNames = model.plan?.fileNames {
                Text(fileNames)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Whether Export would make nothing: no song chosen to export, no
    /// song that can play, or every mix made already, as counted.
    private var makesNothing: Bool {
        if model.scope == .song, selected == nil { return true }
        if model.scope == .library, !songs.contains(where: \.isPlayable) { return true }
        return model.plan?.makesNothing ?? false
    }

    private func finished(_ report: ExportReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(report.summary)
            ForEach(report.problems, id: \.self) { problem in
                TintedIconLabel.problem(problem)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func progressView(
        _ progress: ExportRun.Progress, stopping: Bool = false
    )
        -> some View
    {
        VStack(alignment: .leading, spacing: 8) {
            Text(
                stopping
                    ? "Stopping after this mix…"
                    : progress.songCount > 1
                        ? "Exporting \(progress.song), song \(progress.songNumber) of \(progress.songCount)…"
                        : "Exporting \(progress.song)…"
            )
            .fixedSize(horizontal: false, vertical: true)
            if progress.total > 0 {
                ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                    Text("\(progress.done) of \(progress.total) mixes")
                }
            } else {
                ProgressView().controlSize(.small).accessibilityLabel("Exporting")
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack {
            Spacer()
            switch model.run.mode {
            case .choosing:
                Button("Cancel", role: .cancel) { model.close() }
                    .keyboardShortcut(.cancelAction)
                if let importSongs, !songs.contains(where: \.isPlayable) {
                    // What to do next, where there's nothing to export.
                    Button("Import Songs…", action: importSongs)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Export") { model.start(selected: selected, all: songs) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(makesNothing)
                }
            case .exporting:
                Button("Stop", role: .cancel) { model.stop() }
                    .keyboardShortcut(.cancelAction)
            case .stopping:
                Button("Stop", role: .cancel) {}
                    .keyboardShortcut(.cancelAction)
                    .disabled(true)
            case .finished(_, let folder):
                if let folder {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([folder])
                    }
                }
                Button("Done") { model.close() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

#Preview("A song chosen") {
    ExportSheet(
        model: .preview(), selected: PreviewLibrary.typicalSong, songs: PreviewLibrary.songs)
}

#Preview("A song chosen, dark") {
    ExportSheet(
        model: .preview(), selected: PreviewLibrary.typicalSong, songs: PreviewLibrary.songs
    )
    .preferredColorScheme(.dark)
}

#Preview("No song chosen: all songs") {
    ExportSheet(model: .preview(), selected: nil, songs: PreviewLibrary.songs)
}

#Preview("A song not in standard tuning chosen") {
    ExportSheet(
        model: .preview(retuned: 1), selected: PreviewLibrary.typicalSong,
        songs: PreviewLibrary.songs)
}

#Preview("All songs, one not in standard tuning") {
    ExportSheet(model: .preview(retuned: 1), selected: nil, songs: PreviewLibrary.songs)
}

#Preview("A long title chosen") {
    ExportSheet(
        model: .preview(), selected: PreviewLibrary.longTitleSong, songs: PreviewLibrary.songs)
}

#Preview("Exporting, before the mixes are counted") {
    ExportSheet(
        model: .preview(.exporting(.init(song: PreviewLibrary.typicalSong.name))),
        selected: PreviewLibrary.typicalSong, songs: PreviewLibrary.songs)
}

#Preview("Exporting a long title, song 3 of 14, 3 of 8 mixes") {
    ExportSheet(
        model: .preview(
            .exporting(
                .init(
                    song: PreviewLibrary.longTitleSong.name, songNumber: 3, songCount: 14, done: 3,
                    total: 8))),
        selected: nil, songs: PreviewLibrary.songs)
}

#Preview("Stopping, the mix in hand being made") {
    ExportSheet(
        model: .preview(
            .stopping(
                .init(
                    song: PreviewLibrary.typicalSong.name, songNumber: 2, songCount: 14, done: 3,
                    total: 8))),
        selected: nil, songs: PreviewLibrary.songs)
}

#Preview("Finished") {
    ExportSheet(
        model: .preview(
            .finished(
                .preview(made: 8),
                folder: PreviewLibrary.typicalSong.folder.appending(path: "mixes"))),
        selected: PreviewLibrary.typicalSong, songs: PreviewLibrary.songs)
}

#Preview("Finished, every mix already there") {
    ExportSheet(
        model: .preview(.finished(.preview(made: 0), folder: PreviewLibrary.folder)),
        selected: nil, songs: PreviewLibrary.songs)
}

#Preview("Stopped") {
    ExportSheet(
        model: .preview(.finished(.preview(made: 3, stopped: true), folder: PreviewLibrary.folder)),
        selected: nil, songs: PreviewLibrary.songs)
}

#Preview("Finished, a song with a damaged tuning left out") {
    ExportSheet(
        model: .preview(
            .finished(
                .preview(
                    made: 16,
                    problems: [
                        ExportFailure.tuningDamaged(setAside: "transpose.damaged.txt")
                            .explanation(for: PreviewLibrary.typicalSong.name)
                    ]), folder: PreviewLibrary.folder)),
        selected: nil, songs: PreviewLibrary.songs)
}

#Preview("An empty library") {
    ExportSheet(model: .preview(), selected: nil, songs: [], importSongs: {})
}

extension ExportReport {
    /// A report of `made` mixes, stopped or not, with `problems`, for previews.
    fileprivate static func preview(
        made: Int, stopped: Bool = false, problems: [String] = []
    ) -> ExportReport {
        var report = ExportReport()
        report.add(filesMade: made)
        problems.forEach { report.add(problem: $0) }
        if stopped { report.stop() }
        return report
    }
}
