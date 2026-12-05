import Journal
import SwiftUI

/// Keeps the pedals on the person practicing: each person has their own.
/// Setlists follow the person, and a run through one ends when the window
/// goes anywhere but the song it is playing.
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
    }
}

struct FollowsPerson: ViewModifier {
    let person: UUID?
    @Environment(PedalsModel.self) private var pedals: PedalsModel?

    func body(content: Content) -> some View {
        content.onChange(of: person, initial: true) { _, person in pedals?.use(person: person) }
    }
}
