import Library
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
            // The crossed-out note at the sidebar's own symbol size, not
            // shrunk into a cover's square.
            if song.isPlayable {
                CoverArtView(cover: song.coverArt, fallbackSymbol: "music.note", size: 18)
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
