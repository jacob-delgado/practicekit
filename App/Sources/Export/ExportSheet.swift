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

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Export Practice Mixes").font(.title2.bold())
            switch model.state {
            case .choosing: choices
            case .exporting(let song, let done, let total): progress(song, done: done, total: total)
            case .finished(let files, _):
                Text(files == 0 ? "Every mix was already there." : "Made \(files) files.")
            case .failed(let reason): Text(reason)
            }
            buttons
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            if selected == nil { model.scope = .library }
        }
    }

    private var choices: some View {
        Form {
            Picker("Songs", selection: $model.scope) {
                Text(selected.map { "\($0.name)" } ?? "This song").tag(ExportModel.Scope.song)
                    .disabled(selected == nil)
                Text("All songs").tag(ExportModel.Scope.library)
            }
            .pickerStyle(.radioGroup)
            Picker("Format", selection: $model.format) {
                Text("AAC (small, plays everywhere)").tag(AudioFileFormat.aac)
                Text("Apple Lossless").tag(AudioFileFormat.alac)
                Text("FLAC").tag(AudioFileFormat.flac)
                Text("WAV").tag(AudioFileFormat.wav)
                if MP3Encoder.isAvailable {
                    Text("MP3").tag(AudioFileFormat.mp3)
                }
            }
            .pickerStyle(.radioGroup)
            Toggle("Also make copies at 75% speed", isOn: $model.makesSlowerCopies)
            Toggle("Make every mix equally loud", isOn: $model.matchesLoudness)
            Toggle("Make mixes again that already exist", isOn: $model.replacesExisting)
        }
    }

    private func progress(_ song: String, done: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Exporting \(song)…")
            if total > 0 {
                ProgressView(value: Double(done), total: Double(total)) {
                    Text("\(done) of \(total) mixes")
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
            switch model.state {
            case .choosing:
                Button("Cancel", role: .cancel) { model.cancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Export") { model.start(selected: selected, all: songs) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.scope == .song && selected == nil)
            case .exporting:
                Button("Stop", role: .cancel) { model.cancel() }
                    .keyboardShortcut(.cancelAction)
            case .finished(_, let folder):
                if let folder {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([folder])
                    }
                }
                Button("Done") { model.isPresented = false }
                    .keyboardShortcut(.defaultAction)
            case .failed:
                Button("Done") { model.isPresented = false }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

#Preview {
    ExportSheet(
        model: ExportModel(library: .init(folder: URL(fileURLWithPath: "/tmp/PracticeKit"))),
        selected: nil, songs: [])
}
