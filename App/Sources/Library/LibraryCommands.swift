import SwiftUI

extension FocusedValues {
    /// The import queue of the window in front, for the File menu.
    @Entry var importer: ImportModel?
    /// The export sheet of the window in front, for the File menu.
    @Entry var exporter: ExportModel?
}

/// File → Import Songs… and Export Practice Mixes…, beside New (HIG: "The
/// menu bar").
struct LibraryCommands: Commands {
    @FocusedValue(\.importer) private var importer
    @FocusedValue(\.exporter) private var exporter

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
        }
    }
}
