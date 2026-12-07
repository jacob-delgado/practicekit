import AppKit
import Library
import SwiftUI

/// The library folder, keeping the Mac awake while importing, the space
/// used, and a per-song list to delete stems or mixes.
struct StorageSettingsView: View {
    @State private var model: StorageModel
    @AppStorage(ImportModel.Setting.keepAwake) private var keepAwake = true
    @AppStorage(AppSettings.libraryFolder) private var libraryFolder = ""
    @State private var isChoosingFolder = false

    init(model: StorageModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Form {
            Section("Library") {
                LabeledContent("Folder") {
                    Text(model.location.folder.path(percentEncoded: false))
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                }
                HStack {
                    Spacer()
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([model.location.folder])
                    }
                    Button("Choose…") { isChoosingFolder = true }
                }
                Toggle("Keep the Mac awake while importing", isOn: $keepAwake)
            }
            Section("Space Used") {
                LabeledContent("Stems", value: songBytes(model.stemBytes))
                LabeledContent("Practice mixes", value: songBytes(model.mixBytes))
                LabeledContent("Separation model", value: modelSize)
            }
            Section {
                songs
            } header: {
                Text("Songs")
            } footer: {
                Text(
                    "Deleting stems keeps the song in your library, but it can't play until you import it again. Deleting mixes removes only files Export can make again."
                )
                .foregroundStyle(.secondary)
            }
            if let problem = model.problem {
                Text(problem).foregroundStyle(.red)
            }
        }
        .task { await model.load() }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            // The main window reopens its library when this changes.
            if case .success(let folder) = result {
                libraryFolder = folder.path(percentEncoded: false)
            }
        }
        .confirmationDialog(
            model.pending.map(Self.question) ?? "", isPresented: isConfirming,
            presenting: model.pending
        ) { deletion in
            Button(deletion.part == .stems ? "Delete Stems" : "Delete Mixes", role: .destructive) {
                model.delete(deletion)
            }
        } message: { deletion in
            Text(Self.consequence(of: deletion))
        }
    }

    @ViewBuilder private var songs: some View {
        switch model.reading {
        case .pending:
            Text("Reading the library…")
        case .read(let rows) where rows.isEmpty:
            Text("No songs yet.")
        case .read(let rows):
            ForEach(rows) { row in
                SongStorageRow(row: row) { model.pending = .init(row: row, part: $0) }
            }
        case .failed:
            HStack {
                Text(
                    "PracticeKit can't read the library folder. Check that it's there in Finder, or choose another."
                )
                .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Try Again") { Task { await model.load() } }
            }
        }
    }

    private var modelSize: String {
        switch model.modelSize {
        case .measuring: "Measuring…"
        case .notDownloaded: "Not downloaded"
        case .bytes(let count): Self.bytes(count)
        }
    }

    /// What the songs' files take, once they are read.
    private func songBytes(_ count: Int64) -> String {
        switch model.reading {
        case .pending: "Measuring…"
        case .read: Self.bytes(count)
        case .failed: "Unknown"
        }
    }

    private var isConfirming: Binding<Bool> {
        Binding {
            model.pending != nil
        } set: {
            if !$0 { model.pending = nil }
        }
    }

    private static func question(_ deletion: StorageModel.Deletion) -> String {
        "Delete the \(deletion.part == .stems ? "stems" : "practice mixes") of \(deletion.row.song.name)?"
    }

    private static func consequence(of deletion: StorageModel.Deletion) -> String {
        switch deletion.part {
        case .stems:
            "This frees \(bytes(deletion.row.storage.stems)). The song stays in your library, but it can't play until you import it again."
        case .mixes:
            "This frees \(bytes(deletion.row.storage.mixes)). Export can make them again."
        }
    }

    static func bytes(_ count: Int64) -> String {
        count.formatted(.byteCount(style: .file))
    }
}

/// One song: what its stems and mixes take, and buttons to delete them.
private struct SongStorageRow: View {
    let row: StorageModel.Row
    let delete: (StorageModel.Deletion.Part) -> Void

    var body: some View {
        LabeledContent {
            HStack {
                Button("Delete Stems…") { delete(.stems) }
                    .disabled(row.storage.stems == 0)
                    .accessibilityLabel("Delete Stems of \(row.song.name)")
                Button("Delete Mixes…") { delete(.mixes) }
                    .disabled(row.storage.mixes == 0)
                    .accessibilityLabel("Delete Mixes of \(row.song.name)")
            }
        } label: {
            Text(row.song.name)
            Text(Self.sizes(of: row.storage))
        }
    }
}

extension SongStorageRow {
    /// "Stems 140 MB, mixes 48 MB", or "No stems, no mixes".
    fileprivate static func sizes(of storage: SongStorage) -> String {
        let line = "\(part("stems", storage.stems)), \(part("mixes", storage.mixes))"
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    /// "stems 140 MB", or "no stems".
    private static func part(_ name: String, _ bytes: Int64) -> String {
        bytes == 0 ? "no \(name)" : "\(name) \(StorageSettingsView.bytes(bytes))"
    }
}

#Preview("Songs and the separation model") {
    StorageSettingsView(model: .preview(songs: PreviewLibrary.songs)).settingsPane()
}

#Preview("No songs yet") {
    StorageSettingsView(model: .preview(songs: [])).settingsPane()
}

#Preview("Library folder unreadable") {
    StorageSettingsView(model: .previewUnreadable()).settingsPane()
}
