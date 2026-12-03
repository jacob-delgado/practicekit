import SwiftUI

extension FocusedValues {
    /// The import queue of the window in front, for the File menu.
    @Entry var importer: ImportModel?
    /// The library of the window in front, for the Go menu.
    @Entry var library: LibraryModel?
    /// The export sheet of the window in front, for the File menu.
    @Entry var exporter: ExportModel?
    /// Opens the window in front's Share Practice Report sheet.
    @Entry var shareReport: (() -> Void)?
}

/// File → Import Songs…, Export Practice Mixes…, Back Up Library… and
/// Restore from Backup…, beside New (HIG: "The menu bar").
struct LibraryCommands: Commands {
    @FocusedValue(\.importer) private var importer
    @FocusedValue(\.exporter) private var exporter
    @FocusedValue(\.library) private var library
    @FocusedValue(\.shareReport) private var shareReport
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
            Button("Back Up Library…") { BackupActions.backUp() }
            Button("Restore from Backup…") { BackupActions.restore() }
            Divider()
            Button("Share Practice Report…") { shareReport?() }
                .disabled(shareReport == nil)
            Button("Open Report or Reply…") {
                ReportFiles.open { openWindow(id: "review", value: $0) }
            }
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
