import Library
import SwiftUI

/// A song's row in the sidebar, its whole name in its help where the
/// sidebar cuts it short. A song that can't play says so: its icon a
/// crossed-out note, and in words in its help and to VoiceOver, which
/// can't see the icon.
struct SongRow: View {
    let song: Song

    var body: some View {
        // No color override: forcing a text color defeats the system's
        // selected-row style (dark text on blue fails contrast).
        Label {
            Text(song.name)
        } icon: {
            // The crossed-out note at the sidebar's own symbol size, not
            // shrunk into a cover's square.
            if song.isPlayable {
                CoverArtView(url: song.coverArt, fallbackSymbol: "music.note", size: 18)
            } else {
                Image(systemName: "music.note.slash").frame(width: 18)
            }
        }
        .help(
            song.isPlayable
                ? song.name
                : "\(song.name) can't play: its separated tracks are missing. Choose Import Again… in its menu to play it."
        )
        .accessibilityValue(song.isPlayable ? "" : "Can't play")
    }
}

#Preview("Songs in the sidebar, one too long and one that can't play") {
    List {
        Section("Songs") {
            ForEach(PreviewLibrary.songs) { SongRow(song: $0) }
        }
    }
    .listStyle(.sidebar)
    // The sidebar's width at the window's first size.
    .frame(width: 240, height: 220)
}
