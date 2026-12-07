import Journal
import Library
import SwiftUI

/// The people who practice on this Mac: add, edit and remove them.
struct PeopleSettingsView: View {
    let journal: Journal?
    let problems: LibraryProblems
    /// Shows the Library pane, where another library folder is chosen.
    let showLibrary: () -> Void
    /// Made once the pane shows, not as it is made: SwiftUI makes the pane
    /// again whenever Settings redraws, and the model reads the journal.
    @State private var model: PeopleModel?

    var body: some View {
        // A stack, not a Group: a Group hands its modifiers to what is in
        // it, so with no model yet there was no task to make one, and no
        // frame, and Settings opened empty.
        ZStack {
            if let model {
                PeoplePane(model: model, problems: problems, showLibrary: showLibrary)
            }
        }
        .task {
            if model == nil { model = PeopleModel(journal: journal, problems: problems) }
        }
    }
}

/// The people, each with Edit… and Remove…, and Add Person….
private struct PeoplePane: View {
    @Bindable var model: PeopleModel
    let problems: LibraryProblems
    let showLibrary: () -> Void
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
                            Text(person.role == .teacher ? "Teacher" : "Student")
                        } icon: {
                            Avatar(person: person)
                        }
                    }
                }
            } footer: {
                HStack {
                    Text("Everyone here keeps their own journal on this Mac.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Add Person…") { model.isAdding = true }
                }
            }
            LibraryProblemBanner(problems: problems, showLibrary: showLibrary)
        }
        .onReceive(NotificationCenter.default.publisher(for: .peopleChanged)) { note in
            if (note.object as? PeopleModel) !== model { model.reload() }
        }
        .sheet(isPresented: $model.isAdding) {
            PersonSheet(title: "Add a Person", action: "Add") { model.add(name: $0, role: $1) }
        }
        .sheet(item: $editing) { person in
            PersonSheet(
                title: "Edit \(person.name)", action: "Save", name: person.name, role: person.role,
                lookups: model.lookups(for: person) ?? OnlineChoice(),
                saveLookups: { model.setLookups($0, for: person) },
                save: { model.update(person, name: $0, role: $1) })
        }
        .confirmationDialog(
            "Remove \(removing?.name ?? "")?", isPresented: isConfirming, presenting: removing
        ) { person in
            Button("Remove \(person.name)", role: .destructive) { model.remove(person) }
        } message: { person in
            Text(
                "\(person.name)'s sessions, goals and journal are deleted from this Mac. This can't be undone."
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

#Preview("One student") {
    let library = PreviewLibrary.empty()
    return PeopleSettingsView(journal: library.journal, problems: library.problems, showLibrary: {})
        .settingsPane()
}

#Preview("A student and a teacher") {
    let library = PreviewLibrary.empty()
    library.problems.attempt(.notSaved("the teacher")) {
        _ = try library.journal?.addPerson(named: "Alexandra Montgomery-Rivera", role: .teacher)
    }
    return PeopleSettingsView(journal: library.journal, problems: library.problems, showLibrary: {})
        .settingsPane()
}

#Preview("Journal didn't open") {
    let problems = LibraryProblems()
    problems.noteNotOpened()
    return PeopleSettingsView(journal: nil, problems: problems, showLibrary: {}).settingsPane()
}
