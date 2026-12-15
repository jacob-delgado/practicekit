import AppKit
import Audio
import Library
import Pipeline
import Practice
import SwiftUI
import Tuner

/// The Import screen: the separation model's state, the queue of songs with
/// what is happening to each, and the import settings (docs/design.md,
/// *Import*).
struct ImportView: View {
    @Bindable var model: ImportModel
    @AppStorage(ImportModel.Setting.keepAwake, store: AppSettings.store) private var keepAwake =
        true
    @AppStorage(ImportModel.Setting.notify, store: AppSettings.store) private var notify = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            ModelStatusView(model: model)
            if model.queue.items.isEmpty {
                EmptyStateView(
                    title: "Drop Songs Here", symbol: "square.and.arrow.down",
                    message:
                        "Drag songs (M4A, MP3, WAV, FLAC, AIFF) or videos (MOV, MP4) into this window, or click Import Songs.",
                    actions: [.init(title: "Import Songs…") { model.chooseFiles() }]
                )
            } else {
                queue
            }
            settings
        }
        .padding(20)
        .navigationTitle("Import")
        .task { await model.measureFreeSpace() }
    }

    /// The title, and the queue's buttons once there is a queue: until
    /// then, Import Songs… is the empty list's own, named as the File
    /// menu's item and every other screen's button are.
    private var header: some View {
        PageHeader(title: "Import Songs") {
            if model.queue.items.contains(where: { $0.status.isFinished }) {
                Button("Clear Finished") { model.clearFinished() }
            }
            if !model.queue.items.isEmpty {
                Button("Import Songs…") { model.chooseFiles() }
            }
        }
    }

    /// What the separator does for the songs here.
    private var separator: ImportRow.Separator {
        switch model.separation.state {
        case .ready:
            model.runner.waitsForAnotherImport ? .separatingAnotherWindowsSong : .separatingIt
        case .verifying: .beingChecked
        case .checking, .missing, .downloading, .paused, .wontStart, .downloadFailed, .noFolder:
            .notReady
        }
    }

    /// The songs, in a stack rather than a `List`: a list's row could keep
    /// the accessibility of what it showed before, and VoiceOver read a
    /// song as "Separating the instruments… 100%" once the screen said it
    /// was imported. Not a lazy stack, which builds only the rows in view:
    /// VoiceOver, Tab and a UI test couldn't reach the songs below them
    /// until the queue was scrolled. Each song's preview reads its stems
    /// only as it comes into view, so a long queue doesn't read them all
    /// at once, and stops a stem it plays as it leaves view, as the list
    /// did.
    private var queue: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(model.queue.items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        if item.id != model.queue.items.first?.id { Divider() }
                        ImportRow(
                            item: item,
                            preview: item.status.isImported ? model.previews[item.id] : nil,
                            separator: separator, mixesGoToTheTrash: model.libraryHasTrash,
                            stop: { model.stop(item.id) }, remove: { model.remove(item.id) },
                            importAgain: { model.importAgain(item.id) })
                    }
                }
            }
            // Named on the stack: named on the scroll view, it left the
            // stack inside an unnamed group, which the audit refuses. The
            // name says how many songs, as VoiceOver said of the list: a
            // value set on the group never reached accessibility.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(
                Text("Import Queue, ^[\(model.queue.items.count) song](inflect: true)"))
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Keep this Mac awake while importing", isOn: $keepAwake)
            Toggle("Tell me when each song is ready", isOn: $notify)
                .task(id: notify) { if notify { await model.askToNotify() } }
            if notify && model.notificationsBlocked {
                HStack {
                    TintedIconLabel.problem(
                        "PracticeKit isn't allowed to send notifications, so it can't tell you. Allow them in System Settings."
                    )
                    .acrossTheRow()
                    Button("Open Notification Settings", action: openNotificationSettings)
                }
            }
            // Not fixedSize: with it, the screen grew taller than the
            // window, and the queue's rows went out of reach.
            HStack(alignment: .firstTextBaseline) {
                Text(model.spaceSummary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([model.libraryFolder])
                }
            }
        }
    }

    private func openNotificationSettings() {
        if let url = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        {
            NSWorkspace.shared.open(url)
        }
    }
}

/// One song in the queue: its name, what is happening to it, and what can be
/// done about it.
private struct ImportRow: View {
    /// What the separator does for a song as it reaches separating: one
    /// song separates at a time, and a separator that failed to start is
    /// checked before any song goes on. Songs wait while it is checked, or
    /// isn't ready, the box above saying why.
    enum Separator {
        case separatingIt
        case separatingAnotherWindowsSong
        case beingChecked
        case notReady

        /// Whether the songs waiting wait for the separator, not their turn.
        var keepsSongsWaiting: Bool { self == .beingChecked || self == .notReady }
    }

    let item: ImportQueue.Item
    let preview: StemPreviewModel?
    /// What the separator does for the song as it reaches separating.
    let separator: Separator
    /// Whether Separate Again puts the song's mixes in the Trash: a disk
    /// without one keeps them aside in the song's folder.
    let mixesGoToTheTrash: Bool
    let stop: () -> Void
    let remove: () -> Void
    let importAgain: () -> ImportRunner.AgainAnswer
    @State private var isAskingToReplace = false
    /// Whether the row is too narrow for a progress bar beside its words,
    /// which it squeezed into a word a line: the bar goes under them.
    @State private var isNarrow = false

    /// The narrowest row with the progress bar beside the words: the
    /// smallest window's queue is 480.
    private nonisolated static let narrowestBesideBar = 600.0

    private var name: String { item.file.deletingPathExtension().lastPathComponent }

    /// The stage it is at, while it imports and Stop isn't pressed.
    private var stage: ImportStage? {
        if case .importing(let progress) = item.status { progress.stage } else { nil }
    }

    /// The stems saved so far, each appearing as its file is written.
    private var savedStems: [Stem] { item.status.progress?.savedStems ?? [] }

    /// What analysis found: so far, while it imports, and once imported.
    private var found: SongInfo? {
        switch item.status {
        case .imported(_, let found), .partlyImported(_, _, let found): return found
        case .waiting, .importing, .stopping, .alreadyInLibrary, .stopped, .failed: break
        }
        return item.status.progress?.found
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(symbolTint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).fontWeight(.medium)
                Text(statusText)
                if let foundText {
                    Text(foundText)
                }
                ForEach(item.concerns, id: \.explanation) { concern in
                    // Only the symbol is orange: orange text fails contrast.
                    Label {
                        Text(concern.explanation)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                }
                if let preview {
                    StemPreviewView(model: preview, song: name)
                        .padding(.top, 4)
                }
                if isNarrow, item.status.progress != nil {
                    progress.padding(.top, 4)
                }
            }
            Spacer()
            if !isNarrow, item.status.progress != nil {
                progress.frame(width: 140)
            }
            actions
        }
        .padding(.vertical, 4)
        .onGeometryChange(for: Bool.self) { geometry in
            geometry.size.width < Self.narrowestBesideBar
        } action: {
            isNarrow = $0
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }

    /// How far it has come: a bar while it separates or saves, a spinner
    /// otherwise, and as it stops.
    @ViewBuilder
    private var progress: some View {
        if case .separating(let fraction) = stage, separator == .separatingIt {
            ProgressView(value: fraction).accessibilityLabel("Separating")
        } else if stage == .saving {
            ProgressView(value: Double(savedStems.count), total: Double(Stem.allCases.count))
                .accessibilityLabel(statusText)
        } else {
            ProgressView().controlSize(.small).accessibilityLabel(statusText)
        }
    }

    @ViewBuilder
    private var actions: some View {
        // Only where it can help: a file that isn't audio stays so.
        if item.status.canImportAgain {
            // A song in the library has its separated tracks made again:
            // minutes of work, and the tracks it has gone. Asked first,
            // and asked too when Import Again finds the library has come
            // to have the song, as the row turns into Separate Again.
            Group {
                switch item.again {
                case .separateAgain:
                    Button("Separate Again") { isAskingToReplace = true }
                        .help("Makes this song's instrument tracks again from this file")
                case .importAgain:
                    Button("Import Again") {
                        if importAgain() == .asksFirst { isAskingToReplace = true }
                    }
                }
            }
            .confirmationDialog(
                "Separate “\(item.songInLibrary ?? name)” again?",
                isPresented: $isAskingToReplace, titleVisibility: .visible
            ) {
                Button("Separate Again") { _ = importAgain() }
            } message: {
                Text(separateAgainQuestion)
            }
        }
        switch item.status {
        case .imported, .partlyImported, .alreadyInLibrary, .stopped, .failed:
            if item.songInLibrary == nil {
                Button("Remove from List", action: remove)
            } else {
                Button("Remove from List", action: remove)
                    .help("Takes it off this list. The song stays in your library.")
                    .accessibilityHint("The song stays in your library.")
            }
        case .waiting: Button("Don't Import", action: remove)
        case .importing, .stopping:
            // Kept as the song stops, dimmed, so the row doesn't move under
            // the pointer.
            Button("Stop", action: stop).disabled(!item.status.canStop)
        }
    }

    /// What Separate Again does, as it asks: what lines up after, and
    /// where the song's mixes go, made from the old tracks, as the disk
    /// allows.
    private var separateAgainQuestion: String {
        let song = item.songInLibrary ?? name
        let mixes =
            mixesGoToTheTrash
            ? "Any mixes of “\(song)” go to the Trash, as they were made from the old tracks."
            : "This disk has no Trash, so any mixes of “\(song)” are moved into an “Earlier mixes” folder beside them, as they were made from the old tracks."
        return
            "PracticeKit makes its instrument tracks again from this file, which takes a few minutes. Everything you've added stays at the same times, so it lines up only if this file is the same recording, starting at the same point. "
            + mixes
    }

    /// What was found: the tempo and how far the recording sits from
    /// standard pitch, known in seconds while the instruments take minutes
    /// to separate. Pitch, not tuning: a guitar's tuning is its strings.
    private var foundText: String? {
        guard let found else { return nil }
        var parts: [String] = []
        if let tempo = found.tempoBPM {
            parts.append(TempoCertainty.estimated.said(Int(tempo.rounded())))
        }
        if let offset = found.tuningOffset {
            let cents = Int((offset.value * 100).rounded())
            // Within what the tuner calls in tune. "A = 440 Hz" is held
            // together, as a line broken inside it reads as two things.
            let standard = "standard pitch (A\u{00A0}=\u{00A0}440\u{00A0}Hz)"
            parts.append(
                Double(abs(cents)) < TunerReading.inTuneCents
                    ? "at \(standard)"
                    : "\(abs(cents)) cents \(cents > 0 ? "sharp" : "flat") of \(standard)")
        }
        let lead = item.status.isImported ? "Found: " : "Found so far: "
        return parts.isEmpty ? nil : lead + parts.joined(separator: ", ")
    }

    private var symbol: String {
        switch item.status {
        case .waiting: "clock"
        case .importing, .stopping: "waveform"
        case .imported: "checkmark.circle"
        // In, with something it was saved without.
        case .partlyImported: "checkmark.circle.trianglebadge.exclamationmark"
        // The song's own note: the list of notes is Setlists'.
        case .alreadyInLibrary: "music.note"
        case .stopped: "stop.circle"
        case .failed: "exclamationmark.triangle"
        }
    }

    /// Green when it's in, red when it failed, so the finished list reads
    /// at a glance; the words beside say the same.
    private var symbolTint: AnyShapeStyle {
        switch item.status {
        case .imported: AnyShapeStyle(.green)
        case .failed: AnyShapeStyle(.red)
        default: AnyShapeStyle(.secondary)
        }
    }

    private var statusText: String {
        switch item.status {
        case .waiting where separator.keepsSongsWaiting:
            item.estimate.map {
                "Waiting for the instrument separator; this song will take about \($0.formatted(.byteCount(style: .file))) of space"
            }
                ?? "Waiting for the instrument separator"
        case .waiting:
            item.estimate.map {
                "Waiting; it will take about \($0.formatted(.byteCount(style: .file))) of space"
            }
                ?? "Waiting"
        case .importing(let progress): stageText(progress.stage)
        case .stopping: "Stopping…"
        case .imported(let song, _) where song != name:
            // "A different recording" claimed more than a match on name and
            // length knows, and a song goes beside another of its name for
            // other reasons too, as when that folder is an album's.
            "Imported as “\(song)”, beside the \(name) already in your library"
        case .imported: "Imported"
        case .partlyImported(_, let unsaved, _): unsaved.explanation(naming: item.again)
        case .alreadyInLibrary(let song) where song != name: "Already in your library as “\(song)”"
        case .alreadyInLibrary: "Already in your library"
        case .stopped: "Stopped. Your library is as it was."
        case .failed(let failure): failure.explanation(naming: item.again)
        }
    }

    private func stageText(_ stage: ImportStage) -> String {
        switch stage {
        case .reading:
            SongImporter.isVideo(item.file)
                ? "Taking the sound from the video…" : "Reading the file…"
        case .separating where separator == .beingChecked: "Checking the instrument separator…"
        case .separating where separator == .notReady: "Waiting for the instrument separator…"
        case .separating where separator == .separatingAnotherWindowsSong:
            "Waiting for the song importing in another window to finish separating…"
        case .separating(let fraction):
            "Separating the instruments… \(fraction.formatted(.percent.precision(.fractionLength(0))))"
        case .analyzing: "Finding the tempo and pitch…"
        case .saving:
            savedStems.isEmpty
                ? "Saving to your library…"
                : "Saving to your library… \(savedStems.map(\.displayName).formatted(.list(type: .and)))"
        }
    }
}

/// Songs in a preview's queue, waiting their turn.
@MainActor
private let previewWaiting: [ImportModel.PreviewSong] = [
    .init(file: "Harbor Road.m4a", status: .waiting, estimate: 96_000_000),
    .init(
        file: "\(PreviewLibrary.longTitleSong.name).flac", status: .waiting,
        estimate: 182_000_000),
    .init(file: "Rehearsal.mov", status: .waiting, estimate: 64_000_000),
]

/// The screen as the window shows it, `width` by `height`, the import
/// settings kept apart from the app's: "Tell me when each song is ready"
/// on as `notifies` says, whatever another preview left.
@MainActor
private func importPreview(
    _ model: ImportModel, width: CGFloat = 760, height: CGFloat = 640, notifies: Bool = false
) -> some View {
    UserDefaults.previews.set(notifies, forKey: ImportModel.Setting.notify)
    return ImportView(model: model)
        .frame(width: width, height: height)
}

/// A song being separated, with a low bit rate and what was found so far.
@MainActor
private let previewSeparating = ImportModel.PreviewSong(
    file: "Morning Light.mp3",
    status: .importing(
        .init(
            stage: .separating(0.37),
            found: SongInfo(tempoBPM: 76, tuningOffset: Semitones(-0.18)))),
    concerns: [.lowBitRate(kilobitsPerSecond: 128, format: "MP3")])

#Preview("Nothing to import") {
    importPreview(.preview())
}

#Preview("Nothing to import, dark") {
    importPreview(.preview())
        .preferredColorScheme(.dark)
}

#Preview("Notifications aren't allowed") {
    importPreview(.preview(previewWaiting, notificationsAllowed: false), notifies: true)
}

#Preview("Songs waiting for the model") {
    importPreview(.preview(previewWaiting, separation: .missing))
}

#Preview("Downloading the model") {
    importPreview(.preview(previewWaiting, separation: .downloading(0.42)))
}

#Preview("The model's download paused") {
    importPreview(.preview(previewWaiting, separation: .paused(0.42)))
}

#Preview("The model's download failed") {
    importPreview(.preview(previewWaiting, separation: .downloadFailed))
}

#Preview("No folder for the model") {
    importPreview(.preview(previewWaiting, separation: .noFolder))
}

#Preview("Separating, with what was found") {
    importPreview(.preview([previewSeparating] + previewWaiting))
}

#Preview("Separating, dark") {
    importPreview(.preview([previewSeparating] + previewWaiting))
        .preferredColorScheme(.dark)
}

#Preview("Separating, the separator checked") {
    importPreview(
        .preview(
            [previewSeparating] + previewWaiting, separation: .verifying(PreviewLibrary.folder)))
}

// The smallest window (760) less the sidebar as it opens (240).
#Preview("Separating, the smallest window") {
    importPreview(.preview([previewSeparating] + previewWaiting), width: 520, height: 560)
}

#Preview("Saving, the smallest window") {
    let saving = ImportModel.PreviewSong(
        file: "Morning Light.mp3",
        status: .importing(
            .init(
                stage: .saving, found: SongInfo(tempoBPM: 76, tuningOffset: Semitones(0.01)),
                savedStems: [.drums, .bass])))
    return importPreview(.preview([saving] + previewWaiting), width: 520, height: 560)
}

#Preview("Nothing to import, the smallest window") {
    importPreview(.preview(), width: 520, height: 560)
}

#Preview("Saving, two instruments saved") {
    let saving = ImportModel.PreviewSong(
        file: "Morning Light.mp3",
        status: .importing(
            .init(
                stage: .saving, found: SongInfo(tempoBPM: 76, tuningOffset: Semitones(0.01)),
                savedStems: [.drums, .bass])))
    return importPreview(.preview([saving] + previewWaiting))
}

#Preview("Taking the sound from a video") {
    let reading = ImportModel.PreviewSong(
        file: "Rehearsal.mov", status: .importing(.init(stage: .reading)), estimate: 64_000_000)
    return importPreview(.preview([reading]))
}

#Preview("Finished, every outcome") {
    let songs: [ImportModel.PreviewSong] = [
        .init(
            file: "Harbor Road.m4a",
            status: .imported(
                as: "Harbor Road", found: SongInfo(tempoBPM: 92, tuningOffset: Semitones(0.02)))),
        .init(file: "Morning Light.mp3", status: .alreadyInLibrary(as: "Morning Light")),
        .init(file: "Night Drive.mp3", status: .imported(as: "Night Drive 2", found: nil)),
        .init(file: "Harbor Road.wav", status: .alreadyInLibrary(as: "Harbor Road 2")),
        .init(file: "Old Demo.wav", status: .stopped),
        .init(file: "Notes.pdf", status: .failed(.notAudio)),
        .init(file: "Silence.aiff", status: .failed(.silent)),
        .init(file: "Interrupted.m4a", status: .failed(.unexpected)),
        .init(
            file: "Late Rain.m4a",
            status: .partlyImported(as: "Late Rain", without: .artwork, found: nil)),
        .init(file: "Moved Away.m4a", status: .failed(.songGone)),
    ]
    return importPreview(.preview(songs), height: 960)
}
