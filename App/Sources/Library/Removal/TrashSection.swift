import Journal
import PracticeVocabulary
import SwiftUI

/// The songs in the Trash, after the library's songs in the sidebar, only
/// while the Trash holds one: each with Put Back, as a button, in its menu,
/// and as File › Put Back (⌘⌫) while it is chosen. A song emptied from the
/// Trash is listed nowhere (`TrashedSong.stillHeld(_:)`).
struct TrashSection: View {
    let songs: [TrashedSong]
    let putBack: (TrashedSong) -> Void

    var body: some View {
        if !songs.isEmpty {
            Section("Trash") {
                ForEach(songs) { song in
                    // In a stack of its own, tagged there, as the songs'
                    // rows are (App/CLAUDE.md, *Previews*).
                    HStack { TrashedSongRow(song: song) { putBack(song) } }
                        .tag(SidebarItem.trashed(song.id))
                        .contextMenu { Button("Put Back") { putBack(song) } }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Trash")
        }
    }
}

/// A song in the Trash: its title, and Put Back.
private struct TrashedSongRow: View {
    let song: TrashedSong
    let putBack: () -> Void

    var body: some View {
        Label(song.title, systemImage: "trash")
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help("“\(song.title)” is in the Trash. Put it back to practice with it again.")
        Button("Put Back", action: putBack)
            .buttonStyle(.borderless)
            .accessibilityLabel("Put Back “\(song.title)”")
    }
}

#if DEBUG
    /// The section in a sidebar 240 points wide, holding `titles`.
    @MainActor
    private func trashPreview(_ titles: [String]) -> some View {
        List {
            Section("Library") { Label("Import", systemImage: "square.and.arrow.down") }
            TrashSection(
                songs: titles.map {
                    TrashedSong(
                        id: SongID(), title: $0, since: .now, folder: URL(filePath: "/.Trash/x"))
                },
                putBack: { _ in })
        }
        .listStyle(.sidebar)
        .frame(width: 240, height: 320)
    }

    #Preview("A song in the Trash") {
        trashPreview(["Harbor Road"])
    }

    #Preview("Several songs in the Trash, one with a long title, dark") {
        trashPreview([
            "Harbor Road", "Night Drive", "The Longest Song Title Anyone Ever Gave a Song",
        ])
        .preferredColorScheme(.dark)
    }

    #Preview("Nothing in the Trash") {
        trashPreview([])
    }
#endif
