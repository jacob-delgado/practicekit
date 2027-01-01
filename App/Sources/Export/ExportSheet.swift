import AppKit
import Audio
import Journal
import Library
import Pipeline
import SwiftUI
import Tuner

/// The Export Practice Mixes sheet: what to export and how, then progress.
struct ExportSheet: View {
    @Bindable var model: ExportModel
    let selected: Song?
    /// The library's songs, or that they aren't read yet: not read isn't
    /// none, so nothing is counted or offered to import meanwhile.
    let listing: SongListing
    /// How tall the window lets the sheet be; nil where no window holds
    /// it, as in a preview, where it keeps its least height.
    var room: CGFloat?
    /// Closes the sheet to import songs, offered when none can play;
    /// nil offers nothing.
    var importSongs: (() -> Void)?
    /// Closes the sheet to check the chosen song's tempo in Song Tempo,
    /// offered when its mixes' names would give an estimate; nil where
    /// the window can't open Song Tempo for it.
    var checkTempo: (() -> Void)?
    /// Whether what the file names mean is shown, closed as the sheet opens.
    @State private var showsFileNames = false
    /// The person practicing's, whose tuner's A the notices compare with;
    /// a preview without them, at the standard.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?

    /// The sheet's least height: at the main window's smallest it ends
    /// above the window's bottom, its buttons in reach, with room under
    /// the choices for the count and a song's notice.
    private static let leastHeight: CGFloat = 504
    /// The sheet's greatest height, room for the count and a few notices
    /// under the choices; more scrolls.
    private static let greatestHeight: CGFloat = 600
    /// The sheet's height: as tall as the window lets it, from its least
    /// to its greatest, whatever is chosen. A sheet shows centered in
    /// its window, and SwiftUI can't keep its top where it was as it
    /// grows, so a sheet grown to fit the summary moved its choices up
    /// under the pointer just after the click. It follows only the
    /// window.
    private var height: CGFloat {
        min(Self.greatestHeight, max(Self.leastHeight, room ?? Self.leastHeight))
    }

    private var songs: [Song] { listing.songs }
    private var isRead: Bool { listing != .notYetRead }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Export Practice Mixes").sheetTitleStyle()
            Group {
                switch model.run.mode {
                case .choosing: choices
                case .exporting(let progress):
                    progressView(progress, saying: "Exporting \(progress.song)…")
                case .stopping(let progress):
                    progressView(progress, saying: "Stopping after this mix…")
                case .finished(let report, let mixes):
                    ExportFinishedView(report: report, mixes: mixes)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            buttons
        }
        .padding(20)
        .frame(width: 440, height: height)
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
        VStack(alignment: .leading, spacing: 12) {
            form
            // What the choices make, and what the mixes differ by from
            // the record, scrolled past what the sheet has room for.
            ScrollView {
                summary.frame(maxWidth: .infinity, alignment: .leading)
            }
            .modifier(ShowsMoreBelow())
        }
    }

    private var form: some View {
        Form {
            Picker("Songs", selection: $model.scope) {
                // Dimmed, not hidden, with no song chosen: the choice is
                // there once one is.
                Text(selected.map { "\($0.name)" } ?? "This song").tag(ExportModel.Scope.song)
                    .selectionDisabled(selected == nil)
                Text("All songs").tag(ExportModel.Scope.library)
            }
            .pickerStyle(.radioGroup)
            // Radio buttons, as a pop-up has no press action the
            // accessibility audit finds; the summary scrolls below them.
            Picker("Format", selection: $model.format) {
                Text("AAC (small, plays almost anywhere)").tag(AudioFileFormat.aac)
                Text("Apple Lossless").tag(AudioFileFormat.alac)
                Text("FLAC").tag(AudioFileFormat.flac)
                Text("WAV").tag(AudioFileFormat.wav)
                Text("MP3").tag(AudioFileFormat.mp3)
            }
            .pickerStyle(.radioGroup)
            Toggle("Also make the first four mixes at 75% speed", isOn: $model.makesSlowerCopies)
            Toggle(isOn: $model.matchesLoudness) {
                Text("Make every mix equally loud")
                // Both sentences laid out, the other unseen, so the choice
                // below doesn't move as this one is pressed; at their
                // whole height, which the form would cut to a line. The
                // system draws a checkbox's second line small and gray,
                // which fails contrast.
                ZStack(alignment: .topLeading) {
                    Text(Self.equallyLoud).opacity(model.matchesLoudness ? 1 : 0)
                    Text(Self.ownLevels).opacity(model.matchesLoudness ? 0 : 1)
                }
                .fixedSize(horizontal: false, vertical: true)
                .font(.body).foregroundStyle(.primary)
            }
            .accessibilityLabel("Make every mix equally loud")
            // The label set above drops the second line; VoiceOver hears
            // it here.
            .accessibilityHint(model.matchesLoudness ? Self.equallyLoud : Self.ownLevels)
            Toggle("Replace mixes already made", isOn: $model.replacesExisting)
        }
    }

    /// What making every mix equally loud does: a mix whose hits stand far
    /// over its loudness is matched only as far as keeps them crisp
    /// (docs/design.md, *Export*).
    private static let equallyLoud =
        "A mix with sharp hits, such as drums only, may come out quieter than the others, "
        + "so its hits stay crisp."
    /// What the mixes are when not made equally loud: each instrument as
    /// loud as in the record, so a mix of fewer is quieter.
    private static let ownLevels =
        "Each instrument stays as loud as it is in the recording, so drums only is quieter "
        + "than no guitar."

    /// What the choices make and where, the last count kept while the
    /// next is made, then each notice on a line of its own, never
    /// mid-paragraph, where what the mixes differ by from the record is
    /// missed.
    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(
                isRead
                    ? model.plan?.sentence ?? "Counting the mixes to make…"
                    : "Reading your songs…"
            )
            .fixedSize(horizontal: false, vertical: true)
            if isRead {
                ForEach(
                    model.notices(
                        tunerAt: preferences?.pitchOfA ?? .standard,
                        checkingTempo: offersCheckTempo ? .checkTempoButton : .songMenu),
                    id: \.self
                ) { notice in
                    TintedIconLabel.notice(notice)
                }
                // Beside the estimate it checks, the last notice; the
                // buttons' row keeps What the File Names Mean whole.
                if offersCheckTempo, let checkTempo {
                    Button("Check Tempo…", action: checkTempo)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }

    /// What the file names mean, behind a button at the sheet's bottom
    /// left, where a Mac dialog keeps its help, opening a popover: the
    /// people who read the names mostly never see this sheet, and the
    /// sheet keeps its height.
    @ViewBuilder
    private var fileNamesKey: some View {
        if isRead, let fileNames = model.plan?.fileNames, !fileNames.isEmpty {
            Button("What the File Names Mean") { showsFileNames.toggle() }
                .popover(
                    named: "What the File Names Mean", isPresented: $showsFileNames,
                    arrowEdge: .bottom
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(fileNames, id: \.self) { sentence in
                            Text(sentence).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .font(.callout)
                    .frame(width: 360, alignment: .leading)
                    .padding()
                    // Focus brings the popover in front of the sheet, so
                    // Escape closes the popover, not the sheet.
                    .focusable()
                    .focusEffectDisabled()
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

    private func progressView(_ progress: ExportRun.Progress, saying what: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(what)
                .fixedSize(horizontal: false, vertical: true)
            // One bar for the whole export, never one that refills for
            // each song and so seems to go backwards.
            if progress.mixesToMake > 0 {
                ProgressView(
                    value: Double(progress.mixesMade), total: Double(progress.mixesToMake)
                ) {
                    Text(progress.counted)
                }
            } else {
                ProgressView().controlSize(.small).accessibilityLabel("Exporting")
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack {
            if case .choosing = model.run.mode { fileNamesKey }
            Spacer()
            switch model.run.mode {
            case .choosing:
                // Escape closes the file names' key while it shows, never
                // the sheet behind it.
                Button("Cancel", role: .cancel) { model.close() }
                    .keyboardShortcut(showsFileNames ? nil : .cancelAction)
                if let importSongs, isRead, !songs.contains(where: \.isPlayable) {
                    // What to do next, where there's nothing to export.
                    Button("Import Songs…", action: importSongs)
                        .keyboardShortcut(.defaultAction)
                } else if let made = model.plan?.madeMixes {
                    // Not a dead end: the mixes made are what the person
                    // came for, to send on.
                    sendOn(made).keyboardShortcut(.defaultAction)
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
            case .finished(_, .ofSongs(.copying)):
                Button("Stop", role: .cancel) { model.stop() }
                    .keyboardShortcut(.cancelAction)
            case .finished(_, .ofSongs(.stopping)):
                Button("Stop", role: .cancel) {}
                    .keyboardShortcut(.cancelAction)
                    .disabled(true)
            case .finished(_, let mixes):
                sendOn(mixes)
                if model.run.offersExportAgain {
                    // What each failure's sentence says to do once its
                    // cause is put right.
                    Button("Export Again") { model.exportAgain(current: songs) }
                }
                Button("Done") { model.close() }
                    .keyboardShortcut(.defaultAction)
                    // Escape closes it as a Mac sheet closes: nothing is
                    // left to cancel. A sheet's Escape is its cancel
                    // button's key, as nothing in it has the focus
                    // `onExitCommand` needs; unseen, as Done does the same.
                    .background {
                        Button("Close") { model.close() }
                            .keyboardShortcut(.cancelAction)
                            .hidden()
                            .accessibilityHidden(true)
                    }
            }
        }
    }
    /// What sends the mixes made on: one song's folder, shown in Finder;
    /// many songs', each in its own song's folder, copied into one.
    @ViewBuilder
    private func sendOn(_ mixes: ExportRun.Mixes) -> some View {
        switch mixes {
        case .inFolder(let folder):
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            }
        case .ofSongs:
            Button("Copy Mixes To…", action: copyMixes)
        case .none:
            EmptyView()
        }
    }

    /// Asks where to copy many songs' mixes, copies them there, exporting
    /// first from the choices, then shows them in Finder. Cancelled, the
    /// sheet stays as it was.
    private func copyMixes() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Copy"
        panel.message =
            "Choose a folder for the mixes. Each song's mixes go in a folder named for the song."
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        Task {
            let folders = await model.copyMixes(into: folder, selected: selected, all: songs)
            if !folders.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(folders) }
        }
    }
}

extension ExportSheet {
    /// Whether Check Tempo… shows: the song chosen has its mixes' names
    /// give an estimated tempo, and the window can open Song Tempo for it.
    fileprivate var offersCheckTempo: Bool {
        guard checkTempo != nil, model.scope == .song, let plan = model.plan,
            case .chosen(let song) = plan.songs
        else { return false }
        return plan.estimatedSongs.map(\.id) == [song.id]
    }
}

/// The sheet grown to show the summary whole, as far as the window lets
/// it, and the summary scrolled past that.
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

// A song whose tempo was found, not confirmed, in a window that plays
// it, at its first size: the estimate said, and Check Tempo… to check it
// first.
#Preview("A song chosen, its tempo estimated, Check Tempo… offered") {
    ExportSheet(
        model: .preview(), selected: PreviewLibrary.typicalSong,
        listing: .listed(PreviewLibrary.songs), room: 700, checkTempo: {})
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

#Preview("All songs, two notices, in a 13-inch window") {
    ExportSheet(
        model: .preview(retuned: 1, offPitch: 1), selected: nil,
        listing: .listed(PreviewLibrary.songs), room: 560)
}

#Preview("A song chosen, a tall window: the sheet at its greatest height") {
    ExportSheet(
        model: .preview(), selected: PreviewLibrary.typicalSong,
        listing: .listed(PreviewLibrary.songs), room: 900)
}

#Preview("All songs, two notices, the window at its smallest") {
    ExportSheet(
        model: .preview(retuned: 1, offPitch: 1), selected: nil,
        listing: .listed(PreviewLibrary.songs))
}

#Preview("Every mix equally loud, off") {
    let model = ExportModel.preview()
    model.matchesLoudness = false
    return ExportSheet(
        model: model, selected: PreviewLibrary.typicalSong, listing: .listed(PreviewLibrary.songs))
}

#Preview("A long title chosen") {
    ExportSheet(
        model: .preview(), selected: PreviewLibrary.longTitleSong,
        listing: .listed(PreviewLibrary.songs))
}

#Preview("A song chosen, its mixes made before its new artwork") {
    ExportSheet(
        model: .preview(artworkChangedOn: 12), selected: PreviewLibrary.typicalSong,
        listing: .listed(PreviewLibrary.songs))
}

#Preview("A song chosen, its mixes renamed for its tempo, both kinds") {
    ExportSheet(
        model: .preview(renamed: 12, renamedUntimed: 4), selected: PreviewLibrary.typicalSong,
        listing: .listed(PreviewLibrary.songs))
}

#Preview("A song chosen, its mixes renamed to give its tempo") {
    ExportSheet(
        model: .preview(renamed: 12, renamedUntimed: 12), selected: PreviewLibrary.typicalSong,
        listing: .listed(PreviewLibrary.songs))
}

#Preview("A song chosen, its mixes renamed for its confirmed tempo") {
    ExportSheet(
        model: .preview(renamed: 12, renamedUntimed: 4),
        selected: PreviewLibrary.confirmedTempoSong,
        listing: .listed([PreviewLibrary.confirmedTempoSong, PreviewLibrary.lessFamiliarSong]))
}

#Preview("All songs, their mixes renamed for their tempos") {
    ExportSheet(
        model: .preview(renamed: 24, renamedUntimed: 4), selected: nil,
        listing: .listed([PreviewLibrary.confirmedTempoSong, PreviewLibrary.lessFamiliarSong]))
}

#Preview("Finished, a mix the new artwork couldn't reach") {
    var report = ExportReport()
    report.add(filesGivenArtwork: 11)
    report.add(
        artworkNotPutOn: ["\(PreviewLibrary.typicalSong.name) (No Guitar).m4a"],
        of: PreviewLibrary.typicalSong.name)
    return ExportSheet(
        model: .preview(
            .finished(
                report,
                mixes: .inFolder(PreviewLibrary.typicalSong.folder.appending(path: "mixes")))),
        selected: PreviewLibrary.typicalSong, listing: .listed(PreviewLibrary.songs))
}

#Preview("Exporting, before the mixes are counted") {
    ExportSheet(
        model: .preview(.exporting(.init(song: PreviewLibrary.typicalSong.name))),
        selected: PreviewLibrary.typicalSong, listing: .listed(PreviewLibrary.songs))
}

#Preview("Exporting a long title, song 3 of 14, 21 of 112 mixes") {
    ExportSheet(
        model: .preview(
            .exporting(
                .init(
                    song: PreviewLibrary.longTitleSong.name, songNumber: 3, songCount: 14, done: 5,
                    total: 8, madeBefore: 16, mixCount: 112))),
        selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("Stopping, the mix in hand being made") {
    ExportSheet(
        model: .preview(
            .stopping(
                .init(
                    song: PreviewLibrary.typicalSong.name, songNumber: 2, songCount: 14, done: 3,
                    total: 8, madeBefore: 8, mixCount: 112))),
        selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("Finished") {
    ExportSheet(
        model: .preview(
            .finished(
                .preview(made: 8),
                mixes: .inFolder(PreviewLibrary.typicalSong.folder.appending(path: "mixes")))),
        selected: PreviewLibrary.typicalSong, listing: .listed(PreviewLibrary.songs))
}

#Preview("Finished, every mix already there") {
    ExportSheet(
        model: .preview(.finished(.preview(made: 0), mixes: .ofSongs(.notCopied))),
        selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("Stopped") {
    ExportSheet(
        model: .preview(.finished(.preview(made: 3, stopped: true), mixes: .ofSongs(.notCopied))),
        selected: nil, listing: .listed(PreviewLibrary.songs))
}

#Preview("Finished, a song whose mixes folder couldn't be read left out") {
    ExportSheet(
        model: .preview(
            .finished(
                .preview(
                    made: 16,
                    problems: [
                        ExportFailure.mixesNotRead
                            .explanation(for: PreviewLibrary.typicalSong.name)
                    ]), mixes: .ofSongs(.notCopied))),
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
