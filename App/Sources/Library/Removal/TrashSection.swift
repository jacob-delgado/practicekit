import Journal
import PracticeVocabulary
import SwiftUI

/// The songs in the Trash, after the library's songs in the sidebar, only
/// while the Trash holds one, in a section that folds as Finder's do: each
/// by its whole title, with Put Back in its menu, on the screen it shows
/// once chosen (``TrashedSongScreen``) and as Song › Put Back (⌘⌫). A song
/// emptied from the Trash is listed nowhere (`TrashedSong.stillHeld(_:)`).
/// Folded, its header counts the songs in it (``TrashHeader``).
struct TrashSection: View {
    let songs: [TrashedSong]
    let putBack: (TrashedSong) -> Void
    @AppStorage(AppSettings.showsTrash, store: AppSettings.store) private var isExpanded = true

    var body: some View {
        if !songs.isEmpty {
            Section(isExpanded: $isExpanded) {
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
            } header: {
                TrashHeader(songs: songs.count, isFolded: !isExpanded)
            }
        }
    }
}

/// The Trash section's header: its name, and while it is folded, how
/// many songs are in it, as Notes counts the notes in a folder, so a
/// song moved there is seen to have gone somewhere.
struct TrashHeader: View {
    let songs: Int
    let isFolded: Bool
    @State private var isPointedAt = false

    var body: some View {
        HStack {
            Text("Trash")
            Spacer()
            if isFolded {
                // As a row's `.badge` draws its count: in its gray, which
                // reads darker than the header's name, in its weight, not
                // the header's bold, and where it sits, 18 points in from
                // the header's end.
                Text(songs, format: .number)
                    .monospacedDigit()
                    .fontWeight(.regular)
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 18)
                    // The sidebar shows its fold control at the header's
                    // end while the pointer is over the header.
                    .opacity(isPointedAt ? 0 : 1)
                    .accessibilityHidden(true)
            }
        }
        // The count is the heading's value, not part of its name. SwiftUI
        // merges the header into one heading whose name joins its texts'
        // ("Trash, 1 song"), and drops a text the pointer has hidden; as
        // the value, it stays "Trash", read "Trash, 1 song", pointer or not.
        .accessibilityValue(isFolded ? (songs == 1 ? "1 song" : "\(songs) songs") : "")
        .onHover { isPointedAt = $0 }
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
                message: Self.message(song.arrival, at: song.since, now: context.date),
                actions: [.init(title: "Put Back", perform: putBack)])
        }
        .navigationTitle(song.title)
    }

    /// "Moved to the Trash yesterday. Put it back…", the move said as
    /// long ago as it was, just now within the minute; for a song found
    /// there with no date of its move, "PracticeKit found it in the
    /// Trash", naming who, so no one reads it as their own doing, as long
    /// ago as it was found. Emptying the Trash removes the song's takes
    /// too, kept in its folder (`TakeFiles.folder(recordedBy:in:)`), as
    /// Settings says.
    static func message(_ arrival: TrashedSong.Arrival, at date: Date, now: Date) -> String {
        let how =
            switch arrival {
            case .moved: "Moved to the Trash"
            case .found: "PracticeKit found it in the Trash"
            }
        let when =
            now.timeIntervalSince(date) < 60
            ? "just now" : date.formatted(.relative(presentation: .named))
        return "\(how) \(when). Put it back to practice it again. Emptying the "
            + "Trash removes it for good, with every take recorded along with it; its "
            + "practice history stays."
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

    // A section of its own, folded, stands in for TrashSection's: its
    // fold is an @AppStorage flag every preview shares, so folding it
    // here would fold every other Trash preview too.
    #Preview("Three songs in the Trash, folded") {
        List {
            // Import's count of songs importing, a row's `.badge`, beside
            // the Trash's, which takes its gray and its place.
            Section("Library") {
                Label("Import", systemImage: "square.and.arrow.down").badge(2)
            }
            Section(isExpanded: .constant(false)) {
                Label("Harbor Road", systemImage: "trash")
            } header: {
                TrashHeader(songs: 3, isFolded: true)
            }
        }
        .listStyle(.sidebar)
        .frame(width: 240, height: 320)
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

    #Preview("A song found in the Trash, chosen") {
        TrashedSongScreen(
            song: TrashedSong(
                id: SongID(), title: "Harbor Road", since: .now - 7_200,
                folder: URL(filePath: "/.Trash/x"), arrival: .found),
            putBack: {}
        )
        .frame(width: 640, height: 420)
    }
#endif
