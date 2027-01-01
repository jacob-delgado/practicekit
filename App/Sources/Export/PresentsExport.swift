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
    /// The player the window shows, whose Song Tempo Check Tempo… opens
    /// for the song chosen, when it plays that song.
    let player: PlayerModel?
    @State private var choosesFilesOnceClosed = false
    @State private var checksTempoOnceClosed = false
    /// How tall the window lets the sheet be: a sheet shows centered in
    /// the window, so as tall as keeps its top under the toolbar, a
    /// little apart.
    @State private var room: CGFloat?

    /// The space a sheet as tall as it may be leaves between it and the
    /// toolbar, and the window's bottom.
    private static let marginAroundTheSheet: CGFloat = 2

    func body(content: Content) -> some View {
        content
            // The content fills the window inside its insets, the toolbar
            // the top one: the window is as tall as both together, and a
            // sheet centered there under the toolbar leaves as much free
            // at the window's bottom.
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.size.height + geometry.safeAreaInsets.bottom - geometry.safeAreaInsets.top
            } action: { centeredUnderTheToolbar in
                room = centeredUnderTheToolbar - 2 * Self.marginAroundTheSheet
            }
            .sheet(isPresented: $exports.isPresented, onDismiss: chooseFilesIfAsked) {
                ExportSheet(
                    model: exports, selected: selected, listing: listing, room: room,
                    importSongs: {
                        choosesFilesOnceClosed = true
                        exports.close()
                    },
                    checkTempo: playerOfTheSongChosen.map { _ in
                        {
                            checksTempoOnceClosed = true
                            exports.close()
                        }
                    }
                )
                .presentationPreventsAppTermination(QuitSaves.shared.anExportWorks)
            }
    }

    /// The window's player where it plays the song chosen, ready for its
    /// Song Tempo, as Song › Song Tempo… asks; nil elsewhere.
    private var playerOfTheSongChosen: PlayerModel? {
        guard let player, let selected, player.song.id == selected.id, !player.isFindingTempo
        else { return nil }
        return player
    }

    /// Once the sheet has gone, what its button asked: the panel to
    /// choose songs, or Song Tempo for the song chosen.
    private func chooseFilesIfAsked() {
        if checksTempoOnceClosed {
            checksTempoOnceClosed = false
            playerOfTheSongChosen?.isShowingTempo = true
        }
        guard choosesFilesOnceClosed else { return }
        choosesFilesOnceClosed = false
        chooseFiles()
    }
}
