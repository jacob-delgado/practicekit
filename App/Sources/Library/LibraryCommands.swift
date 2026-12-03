import SwiftUI

extension FocusedValues {
    /// The import queue of the window in front, for the File menu.
    @Entry var importer: ImportModel?
    /// The library of the window in front, for the Go menu.
    @Entry var library: LibraryModel?
    /// The export sheet of the window in front, for the File menu.
    @Entry var exporter: ExportModel?
}

/// File → Import Songs…, Export Practice Mixes…, Back Up Library… and
/// Restore from Backup…, beside New (HIG: "The menu bar").
struct LibraryCommands: Commands {
    @FocusedValue(\.importer) private var importer
    @FocusedValue(\.exporter) private var exporter
    @FocusedValue(\.library) private var library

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
            Button("Back Up Library…") { BackupActions.backUp() }
            Button("Restore from Backup…") { BackupActions.restore() }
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
