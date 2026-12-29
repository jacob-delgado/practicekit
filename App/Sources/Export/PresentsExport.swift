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
    /// How tall the window lets the sheet grow: a sheet shows centered in
    /// the window, so as tall as keeps its top under the toolbar, a
    /// little apart.
    @State private var room: CGFloat?

    /// The space a sheet grown as tall as it may leaves between it and
    /// the toolbar, and the window's bottom.
    private static let marginAroundTheSheet: CGFloat = 2

    func body(content: Content) -> some View {
        content
            // The content fills the window inside its insets, the toolbar
            // the top one: the window is as tall as both together, and a
            // sheet centered there under the toolbar leaves as much free
            // at the window's bottom.
            .onGeometryChange(for: CGFloat.self) { content in
                content.size.height + content.safeAreaInsets.bottom - content.safeAreaInsets.top
            } action: { centeredUnderTheToolbar in
                room = centeredUnderTheToolbar - 2 * Self.marginAroundTheSheet
            }
            .sheet(isPresented: $exports.isPresented, onDismiss: chooseFilesIfAsked) {
                ExportSheet(model: exports, selected: selected, listing: listing, room: room) {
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
