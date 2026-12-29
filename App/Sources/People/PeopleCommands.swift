import Journal
import SwiftUI

/// File › Who's Practicing: the people, the one practicing checked, to
/// choose someone else from the menu bar as from any window's person menu,
/// and with VoiceOver or the keyboard alone; dimmed under what's left to
/// do while a session holds who's practicing, and while a sheet shows,
/// as a switch can ask a question of its own (``SheetInFront``). In File,
/// with the library's commands, rather than a menu of its own: the HIG
/// asks for the menus an app needs and no more, and who practices, like
/// the library, is what every window opens on. At File's end, after the
/// items the HIG orders (New, Open, Close, Rename…, Move To…, Export
/// As…), as it is none of them.
struct PeopleCommands: Commands {
    /// The open journal's people; nil while it isn't open, when the menu
    /// shows nothing of a journal.
    let people: PeopleModel?

    var body: some Commands {
        CommandGroup(after: .printItem) {
            if let people { menu(of: people) }
        }
    }

    private func menu(of people: PeopleModel) -> some View {
        Group {
            Divider()
            Menu("Who's Practicing") {
                if let whyHeld = people.whyHeld {
                    Text(whyHeld)
                    Divider()
                }
                ForEach(people.people) { person in
                    Toggle(
                        person.role == .teacher ? "\(person.name) (teacher)" : person.name,
                        isOn: Binding {
                            people.current?.id == person.id
                        } set: { chosen in
                            if chosen, !SheetInFront.isShowingNow { people.choose(person) }
                        }
                    )
                    .disabled(people.hold != nil || SheetInFront.shared.isShowing)
                }
            }
        }
    }
}
