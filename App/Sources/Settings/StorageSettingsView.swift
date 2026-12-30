import AppKit
import Library
import PracticeVocabulary
import SwiftUI

/// The library folder, keeping the Mac awake while importing, the space
/// used, and a per-song list to delete stems or mixes, or move a song to
/// the Trash.
struct StorageSettingsView: View {
    @State private var model: StorageModel
    @State private var removal: SongRemoval
    @AppStorage(AppSettings.importKeepsMacAwake, store: AppSettings.store) private var keepAwake =
        true
    @State private var isChoosingFolder = false

    /// The library `model` reads, moving a song to the Trash, noted by
    /// `trash`, saying whose
    /// the takes that go are, as `people` names who's practicing and
    /// everyone else.
    init(model: StorageModel, trash: SongTrash, people: @escaping () -> SongRemoval.People) {
        _model = State(initialValue: model)
        let forget: (SongID) -> Void = { [weak model] in model?.forget($0) }
        _removal = State(
            initialValue: SongRemoval(
                location: model.location, trash: trash, people: people, removed: forget))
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
                // The problem first, by the row and the buttons that put
                // it right, never down among the songs as if they were
                // gone.
                if model.reading == .failed {
                    TintedIconLabel.problem(
                        model.whyNotThere
                            ?? "PracticeKit can't read the library folder. If it's on an external drive, connect it, then click Try Again. Otherwise, click Show in Finder to check that it's there, or click Choose… to use another folder."
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Spacer()
                    if model.reading == .failed {
                        Button("Try Again") { Task { await model.load() } }
                    }
                    Button("Show in Finder") { NSWorkspace.shared.show(model.location.inFinder) }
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
            // Unread, there is no song to list or delete, so neither the
            // list nor what deleting does.
            if model.reading != .failed {
                songsSection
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
            if case .success(let folder) = result { Task { await StorageModel.choose(folder) } }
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

    /// The songs, each with what it takes and what deleting it does.
    private var songsSection: some View {
        Section {
            songs
        } header: {
            Text("Songs")
        } footer: {
            Text(
                "A song's separated tracks are what the player plays: its drums, bass, vocals and everything else, where the guitar is, each apart. Deleting them moves them to the Trash in Finder and keeps the song in your library, but it can't play until you import it again from its original song file. Deleting exported mixes removes files Export can make again; those made before a song was separated again, which it can't, go to the Trash, or, on a drive without one, are deleted for good. Moving a song to the Trash moves its whole folder there, with every take recorded along with it, whoever recorded it. To bring it back, choose it under Trash at the end of the main window's sidebar and click Put Back. Emptying the Trash removes it for good; everyone's practice history stays."
            )
            .foregroundStyle(.primary)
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
                SongStorageRow(row: row) {
                    model.askToDelete($0, of: row)
                } moveToTrash: {
                    removal.ask(about: row.song)
                }
            }
        case .failed:
            // Said by the folder, where Try Again and Choose… are.
            EmptyView()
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

    private var isConfirming: Binding<Bool> {
        Binding {
            model.pending != nil
        } set: {
            if !$0 { model.pending = nil }
        }
    }

    static func question(_ deletion: StorageModel.Deletion) -> String {
        let name = deletion.row.song.name
        return switch deletion.part {
        case .stems: "Delete the separated tracks of “\(name)”?"
        case .mixes: "Delete the exported mixes of “\(name)”?"
        }
    }

    static func confirmation(of deletion: StorageModel.Deletion) -> String {
        switch deletion.part {
        case .stems: "Delete Separated Tracks"
        case .mixes: "Delete Mixes"
        }
    }

    static func consequence(of deletion: StorageModel.Deletion) -> String {
        let storage = deletion.row.storage
        return switch deletion.part {
        case .stems:
            "They go to the Trash in Finder, which frees \(bytes(storage.stems)) once it's emptied. The song stays in your library, but it can't play until you import it again, which needs its original song file."
        case .mixes: storage.deletingMixesSays(hasTrash: deletion.hasTrash)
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
    [AppSettings.libraryFolder, AppSettings.importKeepsMacAwake].forEach(
        UserDefaults.previews.removeObject(forKey:))
    return StorageSettingsView(
        model: model, trash: .preview,
        people: {
            SongRemoval.People(
                practicing: PreviewLibrary.practicing.id, everyone: [PreviewLibrary.practicing.id])
        }
    ).settingsPane()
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

#Preview("Library on a drive not connected") {
    storagePreview(.previewOnADriveNotConnected())
}

#if DEBUG
    /// The Delete question's words (``AlertWords``): Harbor Road's
    /// `part`, on a disk with a Trash or without, as `hasTrash` says.
    @MainActor
    private func deleteWords(
        _ part: StorageModel.Deletion.Part, hasTrash: Bool = true
    ) -> some View {
        let deletion = StorageModel.Deletion(
            row: StorageModel.Row(
                song: PreviewLibrary.typicalSong,
                storage: SongStorage(stems: 140_000_000, mixes: 48_000_000)),
            part: part, hasTrash: hasTrash)
        return AlertWords(
            title: StorageSettingsView.question(deletion),
            message: StorageSettingsView.consequence(of: deletion),
            buttons: [StorageSettingsView.confirmation(of: deletion), "Cancel"],
            destructive: StorageSettingsView.confirmation(of: deletion), hasDefault: false)
    }

    #Preview("Delete a song's separated tracks") {
        deleteWords(.stems)
    }

    #Preview("Delete a song's mixes") {
        deleteWords(.mixes)
    }

    #Preview("Delete a song's mixes, on a disk with no Trash") {
        deleteWords(.mixes, hasTrash: false)
    }
#endif
