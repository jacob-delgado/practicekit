import Journal
import Library
import SwiftUI

/// Keeps the pedals on the person practicing: each person has their own.
/// Setlists follow the person, and are the File menu's to add to; a run
/// through one ends when the window goes anywhere but the song it is
/// playing.
struct FollowsSetlists: ViewModifier {
    let selection: SidebarItem?
    let person: Person?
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
            .onChange(of: person?.id, initial: true) { setlists.refresh(for: person) }
            .focusedSceneValue(\.setlists, setlists)
    }
}

struct FollowsPerson: ViewModifier {
    let person: UUID?
    @Environment(PedalsModel.self) private var pedals: PedalsModel?

    func body(content: Content) -> some View {
        content.onChange(of: person, initial: true) { _, person in pedals?.use(person: person) }
    }
}

/// While a session runs, the window keeps its person and the rig counts its
/// playing as the session's; a person being removed takes their unsaved
/// playing with them, and another window's people change is read here.
struct FollowsSession: ViewModifier {
    let isUnderway: Bool
    let people: PeopleModel
    let play: PlayModel

    func body(content: Content) -> some View {
        content
            .onChange(of: isUnderway) { _, underway in
                play.sessionChanged(running: underway)
                people.isHeld = underway
            }
            .onReceive(NotificationCenter.default.publisher(for: .personWillBeRemoved)) { note in
                (note.object as? UUID).map(play.personWillBeRemoved)
            }
            .onReceive(NotificationCenter.default.publisher(for: .peopleChanged)) { note in
                if (note.object as? PeopleModel) !== people { people.reload() }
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
