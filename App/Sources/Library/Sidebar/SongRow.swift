import Library
import SwiftUI

/// A song's row in the sidebar. A song that can't play says so: its icon
/// a crossed-out note, and in words in its help and to VoiceOver, which
/// can't see the icon.
struct SongRow: View {
    let song: Song

    var body: some View {
        if song.isPlayable {
            row
        } else {
            row.help(
                "\(song.name) can't play: its separated tracks are missing. Choose Import Again… in its menu to play it."
            )
        }
    }

    private var row: some View {
        // No color override: forcing a text color defeats the system's
        // selected-row style (dark text on blue fails contrast).
        Label {
            name
        } icon: {
            // The crossed-out note at the sidebar's own symbol size, not
            // shrunk into a cover's square.
            if song.isPlayable {
                CoverArtView(url: song.coverArt, fallbackSymbol: "music.note", size: 18)
            } else {
                Image(systemName: "music.note.slash").frame(width: 18)
            }
        }
        .accessibilityValue(song.isPlayable ? "" : "Can't play")
    }

    /// The song's name, the whole of it in its help only where the
    /// sidebar cuts it short: help is read to VoiceOver after the name,
    /// so a name shown whole would be heard twice.
    @ViewBuilder private var name: some View {
        if song.isPlayable {
            ViewThatFits(in: .horizontal) {
                Text(song.name)
                Text(song.name).help(song.name)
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
