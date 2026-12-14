import AppKit
import Audio
import Library
import Pipeline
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

/// Asks for, or shows the progress of, the one-time model download.
private struct ModelStatusView: View {
    let model: ImportModel

    var body: some View {
        switch model.separation.state {
        case .downloading(let fraction):
            GroupBox {
                HStack(spacing: 12) {
                    ProgressView(value: fraction) {
                        Text("Downloading the instrument separator")
                    } currentValueLabel: {
                        Text(came(fraction))
                    }
                    Button("Pause Download") { model.separation.pauseDownload() }
                }
            }
        case .paused(let fraction):
            // As it was while it downloaded, so the box doesn't jump: what
            // came is kept, and Resume carries on from there.
            GroupBox {
                HStack(spacing: 12) {
                    ProgressView(value: fraction) {
                        Text("Download paused")
                    } currentValueLabel: {
                        Text(came(fraction))
                    }
                    Button("Resume Download") { model.downloadModel() }
                }
            }
        case .missing where model.isBusy:
            GroupBox {
                HStack {
                    Text(
                        "Songs wait here until PracticeKit downloads its instrument separator (\(model.separation.downloadSize), once)."
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Download Separator") { model.downloadModel() }
                }
            }
        case .downloadFailed where model.isBusy:
            GroupBox {
                HStack {
                    TintedIconLabel.problem(
                        "The instrument separator couldn't be downloaded. Check your internet connection, then try again."
                    )
                    Spacer()
                    Button("Try Again") { model.downloadModel() }
                }
            }
        case .noFolder where model.isBusy:
            GroupBox {
                TintedIconLabel.problem(
                    "PracticeKit can't open the Application Support folder in your Library, so it has nowhere to keep the instrument separator. Check that folder in Finder, then quit and open PracticeKit again."
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        default:
            EmptyView()
        }
    }

    /// How much of the model has come, `fraction` of it, in sizes as
    /// Finder and Safari show a download: a percentage beside a size
    /// mixed two measures.
    private func came(_ fraction: Double) -> String {
        let total = model.separation.downloadBytes
        let come = Int64((fraction * Double(total)).rounded())
        return
            "\(come.formatted(.byteCount(style: .file))) of \(total.formatted(.byteCount(style: .file)))"
    }
}

/// One song in the queue: its name, what is happening to it, and what can be
/// done about it.
private struct ImportRow: View {
    let item: ImportQueue.Item
    let preview: StemPreviewModel?
    let stop: () -> Void
    let remove: () -> Void
    let importAgain: () -> Void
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
        if case .imported(_, let found) = item.status { return found }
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
        if case .separating(let fraction) = stage {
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
            // and named for that, as "Import Again" read as a second copy.
            if let song = item.songInLibrary {
                Button("Separate Again") { isAskingToReplace = true }
                    .help("Makes this song's instrument tracks again from this file")
                    .confirmationDialog(
                        "Separate “\(song)” again?",
                        isPresented: $isAskingToReplace, titleVisibility: .visible
                    ) {
                        Button("Separate Again", action: importAgain)
                    } message: {
                        Text(
                            "PracticeKit separates its instruments again from this file, which takes a few minutes. Everything you've added stays: sections, chords, tab, lyrics, recordings, mix and speed, Key and tuning, any tempo you set, and your practice. They stay at the same times in the song, so they line up only if this file is the same recording."
                        )
                    }
            } else {
                Button("Import Again", action: importAgain)
            }
        }
        switch item.status {
        case .imported, .alreadyInLibrary, .stopped, .failed:
            if item.songInLibrary == nil {
                Button("Remove from List", action: remove)
            } else {
                Button("Remove from List", action: remove)
                    .help("Takes it off this list. The song stays in your library.")
                    .accessibilityHint("The song stays in your library.")
            }
        case .waiting: Button("Don't Import", action: remove)
        case .importing, .stopping:
            if item.status.canStop { Button("Stop", action: stop) }
        }
    }

    /// What was found: the tempo and how far the recording sits from
    /// standard pitch, known in seconds while the instruments take minutes
    /// to separate. Pitch, not tuning: a guitar's tuning is its strings.
    private var foundText: String? {
        guard let found else { return nil }
        var parts: [String] = []
        if let tempo = found.tempoBPM { parts.append("\(Int(tempo.rounded())) BPM") }
        if let offset = found.tuningOffset {
            let cents = Int((offset.value * 100).rounded())
            // Within what the tuner calls in tune. "A = 440" is held
            // together, as a line broken inside it reads as two things.
            let standard = "standard pitch (A\u{00A0}=\u{00A0}440)"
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
        case .alreadyInLibrary: "music.note.list"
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
        case .waiting:
            item.estimate.map {
                "Waiting; it will take about \($0.formatted(.byteCount(style: .file))) of space"
            }
                ?? "Waiting"
        case .importing(let progress): stageText(progress.stage)
        case .stopping: "Stopping…"
        case .imported(let song, _) where song != name:
            "Imported as “\(song)”: a different recording from the \(name) in your library"
        case .imported: "Imported"
        case .alreadyInLibrary(let song) where song != name: "Already in your library as “\(song)”"
        case .alreadyInLibrary: "Already in your library"
        case .stopped: "Stopped"
        case .failed(let failure): failure.explanation
        }
    }

    private func stageText(_ stage: ImportStage) -> String {
        switch stage {
        case .reading:
            SongImporter.isVideo(item.file)
                ? "Taking the sound from the video…" : "Reading the file…"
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
    ]
    return importPreview(.preview(songs), height: 960)
}
