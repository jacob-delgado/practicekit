import Library
import PracticeVocabulary
import SwiftUI

/// A song's row in the sidebar. A song that can't play says so: its icon
/// a crossed-out note, "Can't play" to VoiceOver, which can't see the
/// icon, and in its tooltip, which starts with the song's whole name, as
/// the sidebar may cut it short, then says why and what to do. Help sets
/// the accessibility hint as well as the tooltip, and VoiceOver reads the
/// name and that value already, so the hint is cleared.
struct SongRow: View {
    let song: Song

    var body: some View {
        if song.isPlayable {
            row
        } else {
            row
                .help(
                    "\(song.name) can't play: its separated tracks are missing. Choose Import "
                        + "Again… in its menu to play it."
                )
                .accessibilityHint(Text(""))
        }
    }

    private var row: some View {
        // No color override: forcing a text color defeats the system's
        // selected-row style (dark text on blue fails contrast).
        Label {
            name
            #if DEBUG
                if UITestFaintText.isAsked {
                    Text(UITestFaintText.wordsOnTheSelection).foregroundStyle(.quaternary)
                }
            #endif
        } icon: {
            // With no artwork, the note alone, drawn as the system draws
            // its rows' icons, at the sidebar's own symbol size, as the
            // crossed-out note is, neither shrunk nor cut to a cover's
            // square: on a gray tile it fell under a graphic's 3:1 on the
            // light sidebar, 1.9:1, and on every selection, 1.1 to 1.3:1
            // (2026-12-30).
            if song.isPlayable {
                CoverArtView(
                    cover: song.coverArt, fallbackSymbol: "music.note", size: 18,
                    fallback: .alone)
            } else {
                Image(systemName: "music.note.slash").frame(width: 18)
            }
        }
        .accessibilityValue(song.isPlayable ? "" : "Can't play")
    }

    /// The song's name, the whole of it in a tooltip where the sidebar
    /// cuts it short, its hint cleared as the row's is. A row that can't
    /// play names the song in its own tooltip.
    @ViewBuilder private var name: some View {
        if song.isPlayable {
            ViewThatFits(in: .horizontal) {
                Text(song.name)
                Text(song.name).help(song.name).accessibilityHint(Text(""))
            }
        } else {
            Text(song.name)
        }
    }
}

#Preview("Songs in the sidebar, one cut short and one that can't play") {
    List {
        Section("Songs") {
            ForEach(PreviewLibrary.songs) { SongRow(song: $0) }
        }
    }
    .listStyle(.sidebar)
    // The sidebar's width at the window's first size.
    .frame(width: 240, height: 220)
}

#Preview("Songs in the sidebar, one with artwork") {
    List {
        Section("Songs") {
            ForEach(PreviewLibrary.songsOneWithArtwork) { SongRow(song: $0) }
        }
    }
    .listStyle(.sidebar)
    .frame(width: 240, height: 220)
}

#Preview("Songs in the sidebar, at the Large size") {
    List {
        Section("Songs") {
            ForEach(PreviewLibrary.songsOneWithArtwork) { SongRow(song: $0) }
        }
    }
    .listStyle(.sidebar)
    // As System Settings' sidebar icon size, Large, draws it.
    .environment(\.sidebarRowSize, .large)
    .frame(width: 240, height: 240)
}

/// The preview songs as the sidebar lists them, the first chosen, so a
/// row on the selection shows: its note white, as the system draws a
/// chosen row's icon. The sidebar takes its icons' tint and its
/// selection from the Mac's accent, not `.tint`, so a UI run in the
/// yellow or graphite accent shows them (App/CLAUDE.md, *Writing one*).
private struct ChosenSongInTheSidebar: View {
    @State private var chosen = PreviewLibrary.songs.first?.id

    var body: some View {
        List(selection: $chosen) {
            Section("Songs") {
                ForEach(PreviewLibrary.songs) { song in
                    // In a stack of its own, the tag on it (App/CLAUDE.md,
                    // Previews): a row of this file crashes the preview's
                    // list otherwise.
                    HStack { SongRow(song: song) }.tag(song.id)
                }
            }
        }
        .listStyle(.sidebar)
        .frame(width: 240, height: 220)
    }
}

#Preview("A song chosen, no artwork") {
    ChosenSongInTheSidebar()
}
