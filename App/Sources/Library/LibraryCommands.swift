import Controllers
import SwiftUI

extension FocusedValues {
    /// The import queue of the window in front, for the File menu.
    @Entry var importer: ImportModel?
    /// The library of the window in front, for the Go menu.
    @Entry var library: LibraryModel?
    /// The export sheet of the window in front, for the File menu.
    @Entry var exporter: ExportModel?
    /// The window in front's Share Practice Report sheet.
    @Entry var reportSharing: ReportSharing?
    /// The window in front's way to move a song to the Trash.
    @Entry var songRemoval: SongRemoval?
}

/// File → Import Songs…, Export Practice Mixes…, Move to Trash…, Back Up
/// Library… and Restore from Backup…, beside New (HIG: "The menu bar").
struct LibraryCommands: Commands {
    @FocusedValue(\.importer) private var importer
    @FocusedValue(\.exporter) private var exporter
    @FocusedValue(\.library) private var library
    @FocusedValue(\.reportSharing) private var reportSharing
    @FocusedValue(\.songRemoval) private var songRemoval
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Import Songs…") { importer?.isChoosingFiles = true }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(importer == nil)
            Button("Export Practice Mixes…") {
                exporter?.present()
            }
            .keyboardShortcut("e", modifiers: .command)
            .disabled(exporter == nil)
            Divider()
            // The song the window shows; dimmed while a field types, as
            // ⌘⌫ there deletes to the start of the line.
            Button("Move to Trash…") {
                if let song = library?.selectedSong { songRemoval?.ask(about: song) }
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(
                library?.selectedSong == nil || songRemoval == nil
                    || TextFieldTyping.shared.isTyping)
            Divider()
            Button("Back Up Library…") { BackupActions.backUp() }
            Button("Restore from Backup…") { BackupActions.restore() }
            Divider()
            Button("Share Practice Report…") { reportSharing?.isPresented = true }
                .disabled(reportSharing == nil)
            Button("Open Report or Reply…") {
                ReportFiles.open { openWindow(id: "review", value: $0) }
            }
            #if DEBUG
                if UITestLibrary.isActive {
                    Button("Review This Week’s Report") { reportSharing?.reviewsThisWeek = true }
                    // What a MIDI pedal sends, which no key press can.
                    Button("Pedal: Clean") {
                        NotificationCenter.default.post(
                            name: .controlAction, object: ControlAction.clean.rawValue)
                    }
                }
            #endif
        }
        CommandMenu("Go") {
            Button("Back") { library?.goBack() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(library?.history.canGoBack != true)
            Button("Forward") { library?.goForward() }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(library?.history.canGoForward != true)
        }
    }
}
