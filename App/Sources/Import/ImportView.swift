import Library
import Pipeline
import SwiftUI

/// The Import screen: the separation model's state, the queue of songs with
/// what is happening to each, and the import settings (docs/design.md,
/// *Import*).
struct ImportView: View {
    @Bindable var model: ImportModel
    @AppStorage(ImportModel.Setting.keepAwake) private var keepAwake = true
    @AppStorage(ImportModel.Setting.notify) private var notify = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            ModelStatusView(model: model)
            if model.queue.items.isEmpty {
                EmptyStateView(
                    title: "Drop Songs Here", symbol: "square.and.arrow.down",
                    message:
                        "Drag songs (M4A, MP3, WAV, FLAC, AIFF) or videos (MOV, MP4) into this window, or choose them."
                )
            } else {
                queue
            }
            settings
        }
        .padding(20)
        .navigationTitle("Import")
    }

    private var header: some View {
        PageHeader(title: "Import Songs") {
            if model.queue.items.contains(where: { $0.status.isSettled }) {
                Button("Clear Finished") { model.clearFinished() }
            }
            Button("Choose Songs…") { model.isChoosingFiles = true }
        }
    }

    private var queue: some View {
        List(model.queue.items) { item in
            ImportRow(
                item: item, estimate: model.estimates[item.id],
                concerns: model.concerns[item.id] ?? [], found: model.found[item.id],
                savedStems: model.savedStems[item.id] ?? [],
                preview: item.status == .imported ? model.imported[item.id] : nil,
                stop: { model.stop(item.id) }, remove: { model.remove(item.id) },
                importAgain: { model.importAgain(item.id) })
        }
        .accessibilityLabel("Import Queue")
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Keep this Mac awake while importing", isOn: $keepAwake)
            Toggle("Tell me when each song is ready", isOn: $notify)
                .onChange(of: notify) { _, isOn in
                    if isOn { model.requestNotificationPermission() }
                }
            Text(model.spaceSummary)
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
                ProgressView(value: fraction) {
                    Text("Downloading the separation model")
                } currentValueLabel: {
                    Text(
                        "\(fraction.formatted(.percent.precision(.fractionLength(0)))) of \(model.separation.downloadSize)"
                    )
                }
            }
        case .missing where model.isBusy:
            downloadPrompt(
                "Songs wait here until PracticeKit downloads its separation model (\(model.separation.downloadSize), once)."
            )
        case .failed(let reason) where model.isBusy:
            downloadPrompt(reason)
        default:
            EmptyView()
        }
    }

    private func downloadPrompt(_ message: String) -> some View {
        GroupBox {
            HStack {
                Spacer()
                Button("Download Model") { model.downloadModel() }
            }
        }
    }
}

/// One song in the queue: its name, what is happening to it, and what can be
/// done about it.
private struct ImportRow: View {
    let item: ImportQueue.Item
    let estimate: Int64?
    let concerns: [SourceConcern]
    let found: SongInfo?
    /// The stems saved so far, each appearing as its file is written.
    var savedStems: [Stem] = []
    let preview: StemPreviewModel?
    let stop: () -> Void
    let remove: () -> Void
    let importAgain: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.file.deletingPathExtension().lastPathComponent).fontWeight(.medium)
                Text(statusText)
                if let foundText {
                    Text(foundText).foregroundStyle(.secondary)
                }
                ForEach(concerns, id: \.explanation) { concern in
                    // Only the symbol is orange: orange text fails contrast.
                    Label {
                        Text(concern.explanation)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                }
                if let preview {
                    StemPreviewView(
                        model: preview, song: item.file.deletingPathExtension().lastPathComponent
                    )
                    .padding(.top, 4)
                }
            }
            Spacer()
            if case .importing(let stage) = item.status {
                progress(stage).frame(width: 140)
            }
            actions
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(item.file.deletingPathExtension().lastPathComponent)
    }

    @ViewBuilder
    private func progress(_ stage: ImportStage) -> some View {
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
        if item.status.isSettled {
            Button("Import Again", action: importAgain)
            Button("Remove", action: remove)
        } else {
            Button("Stop", action: stop)
        }
    }

    /// Found so far: the tempo and tuning, known in seconds while the
    /// instruments take minutes to separate.
    private var foundText: String? {
        guard let found, !item.status.isSettled || item.status == .imported else { return nil }
        var parts: [String] = []
        if let tempo = found.tempoBPM { parts.append("\(Int(tempo.rounded())) BPM") }
        if let offset = found.tuningOffset {
            let cents = Int((offset.value * 100).rounded())
            parts.append(
                abs(cents) < 5
                    ? "in standard tuning"
                    : "tuned \(abs(cents)) cents \(cents > 0 ? "sharp" : "flat")")
        }
        return parts.isEmpty ? nil : "Found so far: " + parts.joined(separator: ", ")
    }

    private var symbol: String {
        switch item.status {
        case .waiting: "clock"
        case .importing: "waveform"
        case .imported: "checkmark.circle"
        case .alreadyInLibrary: "music.note.list"
        case .stopped: "stop.circle"
        case .failed: "exclamationmark.triangle"
        }
    }

    private var statusText: String {
        switch item.status {
        case .waiting:
            estimate.map { "Waiting, about \($0.formatted(.byteCount(style: .file)))" } ?? "Waiting"
        case .importing(.reading):
            SongImporter.isVideo(item.file)
                ? "Taking the sound from the video…" : "Reading the file…"
        case .importing(.separating(let fraction)):
            "Separating the instruments… \(fraction.formatted(.percent.precision(.fractionLength(0))))"
        case .importing(.analyzing): "Finding the tempo and tuning…"
        case .importing(.saving):
            savedStems.isEmpty
                ? "Saving to your library…"
                : "Saving to your library… \(savedStems.map { $0.rawValue.capitalized }.formatted(.list(type: .and)))"
        case .imported: "Imported"
        case .alreadyInLibrary: "Already in your library"
        case .stopped: "Stopped"
        case .failed(let reason): reason
        }
    }
}

#Preview {
    ImportView(
        model: ImportModel(
            library: .init(folder: URL(fileURLWithPath: "/tmp/PracticeKit")),
            separation: SeparationModel(store: nil)))
}
