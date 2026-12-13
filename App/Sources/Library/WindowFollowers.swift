import Library
import SwiftUI

/// Offers the person's setlists to the File menu to add to; ends a run
/// through one when the window goes anywhere but the song it is playing.
struct FollowsSetlists: ViewModifier {
    let selection: SidebarItem?
    let setlists: SetlistsModel
    @Binding var run: SetlistRun?

    func body(content: Content) -> some View {
        content
            .onChange(of: selection) { _, selection in
                if let current = run, selection != current.current.map({ .song($0.id) }) {
                    current.stop()
                    run = nil
                }
            }
            .focusedSceneValue(\.setlists, setlists)
    }
}

/// While the window's session runs, the rig counts its playing as the
/// session's.
struct FollowsSession: ViewModifier {
    let sessions: SessionFlow
    let play: PlayModel

    func body(content: Content) -> some View {
        content
            .onChange(of: sessions.isUnderway) { _, underway in
                play.sessionChanged(running: underway)
            }
    }
}

/// Moving songs to the Trash from the window, asked as everywhere, for its
/// sidebar and the File menu; a song going to the Trash from anywhere
/// closes here first, so nothing of it is written after its folder has
/// gone.
struct FollowsRemoval: ViewModifier {
    let library: LibraryModel
    let removal: SongRemoval

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .songWillBeRemoved)) { note in
                if let id = note.object as? Song.ID, library.selection == .song(id) {
                    library.selection = nil
                }
            }
            .modifier(ConfirmsSongRemoval(removal: removal))
            .focusedSceneValue(\.songRemoval, removal)
    }
}
