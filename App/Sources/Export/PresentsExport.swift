import Library
import SwiftUI

/// The window's Export Practice Mixes sheet. With no song that can play,
/// its Import Songs… closes it, then opens the panel to choose songs once
/// it has gone, as a window shows one sheet at a time.
struct PresentsExport: ViewModifier {
    @Bindable var exports: ExportModel
    let selected: Song?
    let listing: SongListing
    /// Opens the panel to choose songs to import.
    let chooseFiles: () -> Void
    @State private var choosesFilesOnceClosed = false

    func body(content: Content) -> some View {
        content.sheet(isPresented: $exports.isPresented, onDismiss: chooseFilesIfAsked) {
            ExportSheet(model: exports, selected: selected, listing: listing) {
                choosesFilesOnceClosed = true
                exports.close()
            }
        }
    }

    private func chooseFilesIfAsked() {
        guard choosesFilesOnceClosed else { return }
        choosesFilesOnceClosed = false
        chooseFiles()
    }
}
