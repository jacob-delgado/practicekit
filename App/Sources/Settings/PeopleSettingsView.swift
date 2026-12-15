import Journal
import Library
import SwiftUI

/// The people who practice on this Mac: add, edit and remove them.
struct PeopleSettingsView: View {
    /// Who's practicing: the library's, shared with every window.
    let model: PeopleModel
    let problems: LibraryProblems
    /// Shows the Library pane, where another library folder is chosen.
    let showLibrary: () -> Void
    @State private var isAdding = false
    @State private var editing: Person?
    @State private var removing: Person?

    var body: some View {
        Form {
            Section {
                ForEach(model.people) { person in
                    LabeledContent {
                        HStack {
                            Button("Edit…") { editing = person }
                                .accessibilityLabel("Edit \(person.name)")
                            Button("Remove…") { removing = person }
                                .accessibilityLabel("Remove \(person.name)")
                                .disabled(model.people.count < 2)
                        }
                    } label: {
                        Label {
                            Text(person.name)
                            // A label's second line is drawn small and gray,
                            // which fails the contrast audit (App/CLAUDE.md).
                            Text(person.role == .teacher ? "Teacher" : "Student")
                                .font(.body).foregroundStyle(.primary)
                        } icon: {
                            Avatar(person: person)
                        }
                    }
                }
            } footer: {
                HStack {
                    Text("Everyone here keeps their own journal on this Mac.")
                        .foregroundStyle(.primary)
                    Spacer()
                    Button("Add Person…") { isAdding = true }
                }
            }
            LibraryProblemBanner(problems: problems, showLibrary: showLibrary)
        }
        .sheet(isPresented: $isAdding) {
            PersonSheet(note: model.addingNote(for:)) { model.add(name: $0, role: $1) }
        }
        .sheet(item: $editing) { person in
            PersonSheet(editing: person.name, role: person.role) {
                model.update(person, name: $0, role: $1)
            }
        }
        .confirmationDialog(
            "Remove \(removing?.name ?? "")?", isPresented: isConfirming, presenting: removing
        ) { person in
            Button("Remove \(person.name)", role: .destructive) { model.remove(person) }
        } message: { person in
            Text(
                "\(person.name)'s sessions, goals, journal and recorded takes are deleted from this Mac. This can't be undone."
            )
        }
    }

    private var isConfirming: Binding<Bool> {
        Binding {
            removing != nil
        } set: {
            if !$0 { removing = nil }
        }
    }
}

/// The pane for `library`'s people, keeping who practices in the
/// previews' settings: adding or removing someone in a live preview
/// chooses who practices there, not in the app.
@MainActor
private func peoplePreview(_ library: PreviewLibrary) -> some View {
    PeopleSettingsView(
        model: PeopleModel(
            journal: library.journal, removedTakes: PreviewLibrary.removedTakes,
            problems: library.problems, defaults: .previews),
        problems: library.problems, showLibrary: {}
    )
    .settingsPane()
}

#Preview("One student") {
    peoplePreview(PreviewLibrary.empty())
}

#Preview("A student and a teacher") {
    let library = PreviewLibrary.empty()
    library.problems.attempt(.notSaved("the teacher")) {
        _ = try library.journal?.addPerson(named: "Alexandra Montgomery-Rivera", role: .teacher)
    }
    return peoplePreview(library)
}

#Preview("Journal didn't open") {
    let problems = LibraryProblems()
    problems.noteNotOpened()
    return PeopleSettingsView(
        model: PeopleModel(
            journal: nil, removedTakes: PreviewLibrary.removedTakes, problems: problems,
            defaults: .previews),
        problems: problems, showLibrary: {}
    )
    .settingsPane()
}
