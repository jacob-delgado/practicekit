import Library
import SwiftUI

/// Add to Setlist, for a song: each of the person's setlists, then a new
/// one with the song, which opens Setlists. In the song's row menu and in
/// the File menu, as the HIG asks a context menu's commands to be in the
/// menu bar too. Dimmed with no song, or one that can't play.
struct AddToSetlistMenu: View {
    /// The song to add: the row's, or the one the window shows; nil with
    /// none chosen.
    let song: Song?
    /// The person's setlists; nil in a window that shows none (Settings,
    /// the Metronome), where File's menu is dimmed.
    let setlists: SetlistsModel?
    /// Shows Setlists, with the new setlist chosen.
    let showSetlists: () -> Void

    var body: some View {
        Menu("Add to Setlist") {
            if let song, let setlists {
                ForEach(setlists.setlists) { setlist in
                    Button(setlist.name) { setlists.append([song], to: setlist) }
                }
                if !setlists.setlists.isEmpty { Divider() }
                Button("New Setlist with This Song") {
                    setlists.add(named: "New Setlist", songs: [song])
                    showSetlists()
                }
            }
        }
        .disabled(song?.isPlayable != true || setlists == nil)
    }
}

/// The menu for `song`, with `named` setlists made.
@MainActor
private func menuPreview(_ song: Song?, setlists named: [String]) -> some View {
    let library = PreviewLibrary.practiced()
    let setlists = SetlistsModel(
        for: library.person, journal: library.journal, problems: library.problems.owned(by: nil))
    for name in named { setlists.add(named: name) }
    return AddToSetlistMenu(song: song, setlists: setlists) {}
        .padding()
}

#Preview("Two setlists") {
    menuPreview(PreviewLibrary.typicalSong, setlists: ["Friday Night", "Warm-up Set"])
}

#Preview("No song chosen") {
    menuPreview(nil, setlists: ["Friday Night"])
}
