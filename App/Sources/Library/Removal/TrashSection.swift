import Journal
import PracticeVocabulary
import SwiftUI

/// The songs in the Trash, after the library's songs in the sidebar, only
/// while the Trash holds one, in a section that folds as Finder's do: each
/// by its whole title, with Put Back in its menu, on the screen it shows
/// once chosen (``TrashedSongScreen``) and as File › Put Back (⌘⌫). A song
/// emptied from the Trash is listed nowhere (`TrashedSong.stillHeld(_:)`).
struct TrashSection: View {
    let songs: [TrashedSong]
    let putBack: (TrashedSong) -> Void
    @AppStorage(AppSettings.showsTrash, store: AppSettings.store) private var isExpanded = true

    var body: some View {
        if !songs.isEmpty {
            Section("Trash", isExpanded: $isExpanded) {
                ForEach(songs) { song in
                    // In a stack of its own, tagged there, as the songs'
                    // rows are (App/CLAUDE.md, *Previews*).
                    HStack {
                        Label(song.title, systemImage: "trash")
                            .lineLimit(1)
                            // What the glyph says, for VoiceOver, as a
                            // song row says "Can't play".
                            .accessibilityValue("In the Trash")
                            .help(
                                "“\(song.title)” is in the Trash. Put it back to practice it "
                                    + "again.")
                    }
                    .tag(SidebarItem.trashed(song.id))
                    .contextMenu { Button("Put Back") { putBack(song) } }
                }
            }
        }
    }
}

/// What a song chosen in the Trash shows: when it went, Put Back, and
/// what emptying the Trash does.
struct TrashedSongScreen: View {
    let song: TrashedSong
    let putBack: () -> Void

    var body: some View {
        // Said again each minute from the move, as the words change
        // then, so "just now" ages while the screen stays.
        TimelineView(.periodic(from: song.since, by: 60)) { context in
            EmptyStateView(
                title: "“\(song.title)” Is in the Trash", symbol: "trash",
                message: Self.message(movedAt: song.since, now: context.date),
                actions: [.init(title: "Put Back", perform: putBack)])
        }
    }

    /// "Moved to the Trash yesterday. Put it back…", the move said as
    /// long ago as it was, just now within the minute.
    static func message(movedAt moved: Date, now: Date) -> String {
        let when =
            now.timeIntervalSince(moved) < 60
            ? "just now" : moved.formatted(.relative(presentation: .named))
        return "Moved to the Trash \(when). Put it back to practice it again. Emptying the "
            + "Trash removes it for good; its practice history is kept."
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

    #Preview("A song in the Trash, chosen, moved yesterday") {
        TrashedSongScreen(
            song: TrashedSong(
                id: SongID(), title: "Harbor Road", since: .now - 86_400,
                folder: URL(filePath: "/.Trash/x")),
            putBack: {}
        )
        .frame(width: 640, height: 420)
    }

    #Preview("A song in the Trash, chosen, moved just now") {
        TrashedSongScreen(
            song: TrashedSong(
                id: SongID(), title: "Harbor Road", since: .now,
                folder: URL(filePath: "/.Trash/x")),
            putBack: {}
        )
        .frame(width: 640, height: 420)
    }
#endif
