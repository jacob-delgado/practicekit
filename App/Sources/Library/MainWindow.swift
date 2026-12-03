import Library
import SwiftUI

/// The main window: the library in the sidebar, the selected song's player
/// in the detail area (HIG: "Sidebars").
struct MainWindow: View {
    @State private var library = LibraryModel()
    @FocusedValue(\.player) private var player

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .frame(minWidth: 760, minHeight: 480)
        .task { library.reload() }
    }

    private var sidebar: some View {
        List(library.songs, selection: $library.selection) { song in
            // No color override: forcing a text color defeats the system's
            // selected-row style (dark text on blue fails contrast). The icon
            // marks a song whose stems are missing.
            Label(song.name, systemImage: song.isPlayable ? "music.note" : "music.note.slash")
                .help(song.isPlayable ? "" : "Stems not found")
        }
        .accessibilityIdentifier("Songs")
        .accessibilityLabel("Songs")
        // The list takes the space bar for itself (type-select), which would
        // hide the Playback menu's shortcut right after choosing a song.
        .onKeyPress(.space) {
            guard let player else { return .ignored }
            player.togglePlay()
            return .handled
        }
        .navigationTitle("Library")
        .navigationSplitViewColumnWidth(min: 200, ideal: 240)
    }

    @ViewBuilder
    private var detail: some View {
        if library.songs.isEmpty {
            EmptyStateView(
                title: "No Songs Yet", symbol: "music.note.list",
                message: "Songs you add to your library appear here.")
        } else if let song = library.selectedSong {
            if song.isPlayable {
                PlayerView(song: song).id(song.id)
            } else {
                EmptyStateView(
                    title: "Stems Not Found", symbol: "waveform.slash",
                    message: "This song's stems were deleted. Import it again to play it.")
            }
        } else {
            EmptyStateView(
                title: "Choose a Song", symbol: "music.note",
                message: "Pick a song from the sidebar to practice with it.")
        }
    }
}

#Preview {
    MainWindow()
}
