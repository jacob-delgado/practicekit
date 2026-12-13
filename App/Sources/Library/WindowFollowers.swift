import Journal
import Library
import SwiftUI

/// Keeps the setlists on the person practicing, and the File menu's to add
/// to; ends a run through one when the window goes anywhere but the song it
/// is playing.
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
            // Someone else chosen, in any window: the setlist stops, as
            // the song it plays pauses.
            .onChange(of: person?.id) {
                run?.stop()
                run = nil
            }
            .focusedSceneValue(\.setlists, setlists)
    }
}

/// Keeps the pedals and the rig on the person practicing, as each person
/// has their own. A switch, made in this window or another, stops the rig
/// and what plays along, and pauses a song playing here
/// (``EnvironmentValues/personPracticing``): what was played so far is
/// kept for whoever played it.
struct FollowsPerson: ViewModifier {
    let person: Person?
    let play: PlayModel
    let along: PlayAlongModel
    @Environment(PedalsModel.self) private var pedals: PedalsModel?

    func body(content: Content) -> some View {
        content
            .onChange(of: person?.id, initial: true) { _, id in pedals?.use(person: id) }
            // Play loads the rigs as it opens; a switch made after changes
            // them where they show.
            .onChange(of: person?.id) {
                play.follow(person)
                along.stop()
            }
            .environment(\.personPracticing, person?.id)
    }
}

extension EnvironmentValues {
    /// Who's practicing, by ID: a song playing pauses as it changes.
    @Entry var personPracticing: UUID?
}

/// While the window's session runs, the rig counts its playing as the
/// session's; until its summary closes, who's practicing stays put in every
/// window. A person being removed takes their unsaved playing with them.
struct FollowsSession: ViewModifier {
    let sessions: SessionFlow
    let people: PeopleModel
    let play: PlayModel

    func body(content: Content) -> some View {
        content
            .onChange(of: sessions.isUnderway) { _, underway in
                play.sessionChanged(running: underway)
            }
            // Held through the summary: what it marks, such as Able to
            // Play, is the session's person's.
            .onChange(of: sessions.session != nil) { _, isOpen in
                if isOpen {
                    people.sessionOpened(in: sessions)
                } else {
                    people.sessionClosed(in: sessions)
                }
            }
            // A window closed mid-session lets go too: its session ends as
            // it goes, with no change left to see here.
            .onDisappear { people.sessionClosed(in: sessions) }
            .onReceive(NotificationCenter.default.publisher(for: .personWillBeRemoved)) { note in
                (note.object as? UUID).map(play.personWillBeRemoved)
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
