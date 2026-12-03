import SwiftUI

extension FocusedValues {
    /// The import queue of the window in front, for the File menu.
    @Entry var importer: ImportModel?
}

/// File → Import Songs…, beside New (HIG: "The menu bar").
struct ImportCommands: Commands {
    @FocusedValue(\.importer) private var importer

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Import Songs…") { importer?.isChoosingFiles = true }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(importer == nil)
        }
    }
}
