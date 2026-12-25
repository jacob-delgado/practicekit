import Library
import SwiftUI

/// The window's Export Practice Mixes sheet. With no song that can play,
/// its Import Songs… closes it, then opens the panel to choose songs once
/// it has gone, as a window shows one sheet at a time. While its export,
/// or a copy of its mixes, works, it refuses Quit, as a sheet does on a
/// Mac; on its choices, or once the work has ended, Quit closes it. It
/// refuses Quit too while another window's export works, as a Quit one
/// sheet refuses closes the rest unasked, and its end would be lost
/// (``QuitSaves/anExportWorks``).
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
            .presentationPreventsAppTermination(QuitSaves.shared.anExportWorks)
        }
    }

    private func chooseFilesIfAsked() {
        guard choosesFilesOnceClosed else { return }
        choosesFilesOnceClosed = false
        chooseFiles()
    }
}
