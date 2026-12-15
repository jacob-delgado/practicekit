import AppKit
import Library
import SwiftUI

/// The library folder, keeping the Mac awake while importing, the space
/// used, and a per-song list to delete stems or mixes, or move a song to
/// the Trash.
struct StorageSettingsView: View {
    @State private var model: StorageModel
    @State private var removal: SongRemoval
    @AppStorage(ImportModel.Setting.keepAwake, store: AppSettings.store) private var keepAwake =
        true
    @AppStorage(AppSettings.libraryFolder, store: AppSettings.store) private var libraryFolder = ""
    @State private var isChoosingFolder = false
    /// The folder chosen while a save that failed would be lost by moving
    /// to it, asked about first.
    @State private var folderAskedAbout: URL?

    init(model: StorageModel) {
        _model = State(initialValue: model)
        _removal = State(
            initialValue: SongRemoval(location: model.location) { [weak model] in
                model?.forget($0)
            })
    }

    var body: some View {
        Form {
            Section("Library") {
                // A form draws a value gray, which fails the contrast
                // audit at body size (App/CLAUDE.md).
                LabeledContent("Folder") {
                    Text(model.location.folder.path(percentEncoded: false))
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                        .foregroundStyle(.primary)
                }
                HStack {
                    Spacer()
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([model.location.folder])
                    }
                    Button("Choose…") { isChoosingFolder = true }
                }
                Toggle("Keep this Mac awake while importing", isOn: $keepAwake)
            }
            Section("Space Used") {
                // Plain words for what import and export make, where
                // "stems" and "separation model" were audio jargon; each
                // primary, as a value drawn gray falls short of the
                // contrast audit at this size.
                LabeledContent("Separated tracks") {
                    Text(songBytes(model.stemBytes)).foregroundStyle(.primary)
                }
                LabeledContent("Exported mixes") {
                    Text(songBytes(model.mixBytes)).foregroundStyle(.primary)
                }
                LabeledContent("Instrument separator") {
                    Text(modelSize).foregroundStyle(.primary)
                }
            }
            Section {
                songs
            } header: {
                Text("Songs")
            } footer: {
                Text(
                    "A song's separated tracks are what the player plays: its drums, bass, vocals and everything else, where the guitar is, each apart. Deleting them moves them to the Trash and keeps the song in your library, but it can't play until you import it again from its original song file. Deleting exported mixes removes only files Export can make again. Moving a song to the Trash takes everything in its folder, your recorded takes too; your practice with it stays in your journal, and dragging its folder back from the Trash brings the song back."
                )
                .foregroundStyle(.primary)
            }
            if let problem = model.problem {
                TintedIconLabel.problem(problem)
            }
        }
        .task { await model.load() }
        // A song moved to the Trash, or imported, from a window: the rows
        // are never a song's that has gone.
        .onReceive(NotificationCenter.default.publisher(for: .libraryChanged)) { _ in
            Task { await model.load() }
        }
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let folder) = result { choose(folder) }
        }
        .alert(
            "Some changes couldn't be saved", isPresented: isAskingAboutLosses,
            presenting: folderAskedAbout
        ) { folder in
            // After the alert has closed, so asking again shows it again.
            Button("Try Again") { Task { choose(folder) } }
            Button("Choose Anyway", role: .destructive) { open(folder) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            let problems = OpenLibrary.current().problems
            Text(
                [
                    problems.lost(by: .choosingAnotherLibrary),
                    problems.keptUntilLeft(by: .choosingAnotherLibrary),
                ]
                .compactMap(\.self).joined(separator: "\n\n"))
        }
        .confirmationDialog(
            model.pending.map(Self.question) ?? "", isPresented: isConfirming,
            presenting: model.pending
        ) { deletion in
            Button(Self.confirmation(of: deletion), role: .destructive) {
                model.delete(deletion)
            }
        } message: { deletion in
            Text(Self.consequence(of: deletion))
        }
        .modifier(ConfirmsSongRemoval(removal: removal))
    }

    @ViewBuilder private var songs: some View {
        switch model.reading {
        case .pending:
            Text("Reading the library…")
        case .read(let rows) where rows.isEmpty:
            Text("No songs yet.")
        case .read(let rows):
            ForEach(rows) { row in
                SongStorageRow(row: row) {
                    model.pending = .init(row: row, part: $0)
                } moveToTrash: {
                    removal.ask(about: row.song)
                }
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

    /// What the songs' files take, once they are read: "None yet" for
    /// nothing, as nothing was imported or exported.
    private func songBytes(_ count: Int64) -> String {
        switch model.reading {
        case .pending: "Measuring…"
        case .read: count == 0 ? "None yet" : Self.bytes(count)
        case .failed: "Unknown"
        }
    }

    /// Moves to the library in `folder`, unless that would lose a save
    /// that failed in this one, which is tried again first, as Quit does,
    /// and asked about if it still fails: the new library's notice starts
    /// afresh.
    private func choose(_ folder: URL) {
        let problems = OpenLibrary.current().problems
        guard !problems.wouldLoseSaves || problems.saveBeforeLeaving() else {
            folderAskedAbout = folder
            return
        }
        open(folder)
    }

    /// Opens the library in `folder`: the main window reopens its library
    /// when this changes.
    private func open(_ folder: URL) {
        libraryFolder = folder.path(percentEncoded: false)
    }

    private var isAskingAboutLosses: Binding<Bool> {
        Binding {
            folderAskedAbout != nil
        } set: {
            if !$0 { folderAskedAbout = nil }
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
        let name = deletion.row.song.name
        return switch deletion.part {
        case .stems: "Delete the separated tracks of \(name)?"
        case .mixes: "Delete the exported mixes of \(name)?"
        }
    }

    private static func confirmation(of deletion: StorageModel.Deletion) -> String {
        switch deletion.part {
        case .stems: "Delete Separated Tracks"
        case .mixes: "Delete Mixes"
        }
    }

    private static func consequence(of deletion: StorageModel.Deletion) -> String {
        let storage = deletion.row.storage
        return switch deletion.part {
        case .stems:
            "They go to the Trash, which frees \(bytes(storage.stems)) once it's emptied. The song stays in your library, but it can't play until you import it again, which needs its original song file."
        case .mixes:
            "This frees \(bytes(storage.mixes)). Export can make them again."
        }
    }

    static func bytes(_ count: Int64) -> String {
        count.formatted(.fileSize)
    }
}

/// One song: what its stems and mixes take, then, on a line of their
/// own, buttons to delete them and one to move the song to the Trash. Beside
/// the words, the buttons wrapped by the length of each song's name, so no
/// two rows lined up.
private struct SongStorageRow: View {
    let row: StorageModel.Row
    let delete: (StorageModel.Deletion.Part) -> Void
    let moveToTrash: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(row.song.name)
            // Primary, as a label's second line drawn gray falls short of
            // the contrast audit at this size.
            Text(Self.sizes(of: row.storage)).foregroundStyle(.primary)
            HStack {
                Button("Delete Separated Tracks…") { delete(.stems) }
                    .disabled(row.storage.stems == 0)
                    .accessibilityLabel("Delete Separated Tracks of \(row.song.name)")
                Button("Delete Mixes…") { delete(.mixes) }
                    .disabled(row.storage.mixes == 0)
                    .accessibilityLabel("Delete Mixes of \(row.song.name)")
                Button("Move to Trash…", action: moveToTrash)
                    .accessibilityLabel("Move \(row.song.name) to the Trash")
                    .help("Move the song's folder, and everything in it, to the Trash")
            }
        }
    }
}

extension SongStorageRow {
    /// "Tracks 140 MB, mixes 48 MB", or "No tracks, no mixes".
    fileprivate static func sizes(of storage: SongStorage) -> String {
        let line = "\(part("tracks", storage.stems)), \(part("mixes", storage.mixes))"
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    /// "tracks 140 MB", or "no tracks".
    private static func part(_ name: String, _ bytes: Int64) -> String {
        bytes == 0 ? "no \(name)" : "\(name) \(StorageSettingsView.bytes(bytes))"
    }
}

/// The Library pane showing `model`, with the previews' settings rather
/// than the app's: Choose… in a live preview never moves the person's
/// library.
@MainActor
private func storagePreview(_ model: StorageModel) -> some View {
    [AppSettings.libraryFolder, ImportModel.Setting.keepAwake].forEach(
        UserDefaults.previews.removeObject(forKey:))
    return StorageSettingsView(model: model).settingsPane()
}

#Preview("Songs and the separation model") {
    storagePreview(.preview(songs: PreviewLibrary.songs))
}

#Preview("No songs yet") {
    storagePreview(.preview(songs: []))
}

#Preview("Library folder unreadable") {
    storagePreview(.previewUnreadable())
}
