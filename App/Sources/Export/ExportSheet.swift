import AppKit
import Audio
import Library
import Pipeline
import SwiftUI

/// The Export Practice Mixes sheet: what to export and how, then progress.
struct ExportSheet: View {
    @Bindable var model: ExportModel
    let selected: Song?
    /// The library's songs, or that they aren't read yet: not read isn't
    /// none, so nothing is counted or offered to import meanwhile.
    let listing: SongListing
    /// Closes the sheet to import songs, offered when none can play;
    /// nil offers nothing.
    var importSongs: (() -> Void)?
    /// Whether what the file names mean is shown, closed as the sheet opens.
    @State private var showsFileNames = false

    private var songs: [Song] { listing.songs }
    private var isRead: Bool { listing != .notYetRead }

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
        .task(id: Choices(model: model, selected: selected, listing: listing)) {
            guard isRead else { return }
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
        /// The songs, nil until they are read.
        let songs: [Song.ID]?

        @MainActor
        init(model: ExportModel, selected: Song?, listing: SongListing) {
            scope = model.scope
            format = model.format
            makesSlowerCopies = model.makesSlowerCopies
            replacesExisting = model.replacesExisting
            self.selected = selected?.id
            songs = listing == .notYetRead ? nil : listing.songs.map(\.id)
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
            Toggle("Replace mixes already made", isOn: $model.replacesExisting)
            Text(
                isRead
                    ? model.plan?.sentence ?? "Counting the mixes to make…"
                    : "Reading your songs…"
            )
            .fixedSize(horizontal: false, vertical: true)
            if isRead, let fileNames = model.plan?.fileNames, !fileNames.isEmpty {
                // Closed, apart from what the choices make: the people
                // who read the names mostly never see this sheet.
                DisclosureGroup(isExpanded: $showsFileNames) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(fileNames, id: \.self) { sentence in
                            Text(sentence).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .font(.callout)
                    .padding(.top, 4)
                } label: {
                    // The words open it too, as in Finder's Get Info, not
                    // only the small triangle beside them.
                    Button("What the file names mean") {
                        withAnimation { showsFileNames.toggle() }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 8)
            }
        }
    }

    /// Whether Export would make nothing, or can't be known to: the songs
    /// not read yet, no song chosen to export, no song that can play, or
    /// every mix made already, as counted.
    private var makesNothing: Bool {
        if !isRead { return true }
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
                if let importSongs, isRead, !songs.contains(where: \.isPlayable) {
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
        model: .preview(), selected: PreviewLibrary.typicalSong,
        listing: .listed(PreviewLibrary.songs))
}

#Preview("A song chosen, dark") {
    ExportSheet(
        model: .preview(), selected: PreviewLibrary.typicalSong,
        listing: .listed(PreviewLibrary.songs)
    )
    .preferredColorScheme(.dark)
}

#Preview("No song chosen: all songs") {
    ExportSheet(model: .preview(), selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("A song not in standard tuning chosen") {
    ExportSheet(
        model: .preview(retuned: 1), selected: PreviewLibrary.typicalSong,
        listing: .listed(PreviewLibrary.songs))
}

#Preview("All songs, one not in standard tuning") {
    ExportSheet(model: .preview(retuned: 1), selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("A long title chosen") {
    ExportSheet(
        model: .preview(), selected: PreviewLibrary.longTitleSong,
        listing: .listed(PreviewLibrary.songs))
}

#Preview("Exporting, before the mixes are counted") {
    ExportSheet(
        model: .preview(.exporting(.init(song: PreviewLibrary.typicalSong.name))),
        selected: PreviewLibrary.typicalSong, listing: .listed(PreviewLibrary.songs))
}

#Preview("Exporting a long title, song 3 of 14, 3 of 8 mixes") {
    ExportSheet(
        model: .preview(
            .exporting(
                .init(
                    song: PreviewLibrary.longTitleSong.name, songNumber: 3, songCount: 14, done: 3,
                    total: 8))),
        selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("Stopping, the mix in hand being made") {
    ExportSheet(
        model: .preview(
            .stopping(
                .init(
                    song: PreviewLibrary.typicalSong.name, songNumber: 2, songCount: 14, done: 3,
                    total: 8))),
        selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("Finished") {
    ExportSheet(
        model: .preview(
            .finished(
                .preview(made: 8),
                folder: PreviewLibrary.typicalSong.folder.appending(path: "mixes"))),
        selected: PreviewLibrary.typicalSong, listing: .listed(PreviewLibrary.songs))
}

#Preview("Finished, every mix already there") {
    ExportSheet(
        model: .preview(.finished(.preview(made: 0), folder: PreviewLibrary.folder)),
        selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("Stopped") {
    ExportSheet(
        model: .preview(.finished(.preview(made: 3, stopped: true), folder: PreviewLibrary.folder)),
        selected: nil, listing: .listed(PreviewLibrary.songs))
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
        selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("The library not read yet") {
    ExportSheet(model: .preview(), selected: nil, listing: .notYetRead, importSongs: {})
}

#Preview("An empty library") {
    ExportSheet(model: .preview(), selected: nil, listing: .listed([]), importSongs: {})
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
