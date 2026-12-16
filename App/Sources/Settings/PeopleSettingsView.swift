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
    /// Who Remove was clicked for, until the takes going with them are
    /// counted.
    @State private var counting: Person?
    @State private var removing: Removing?

    /// Someone asked about removing, and how many takes go with them, nil
    /// when they couldn't be counted.
    struct Removing: Identifiable {
        let person: Person
        let takes: Int?
        var id: Person.ID { person.id }
    }

    var body: some View {
        Form {
            Section {
                ForEach(model.people) { person in
                    LabeledContent {
                        HStack {
                            Button("Edit…") { editing = person }
                                .accessibilityLabel("Edit \(person.name)")
                            Button("Remove…") { counting = person }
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
                    Text("Everyone here keeps their own journal and recorded takes on this Mac.")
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
        .task(id: counting?.id) {
            guard let person = counting else { return }
            let takes = await model.takesRecorded(by: person)
            // Remove clicked for someone else meanwhile asks about them.
            guard !Task.isCancelled, counting?.id == person.id else { return }
            removing = Removing(person: person, takes: takes)
            counting = nil
        }
        .confirmationDialog(
            removing.map(Self.question) ?? "", isPresented: isConfirming, presenting: removing
        ) { asked in
            Button("Remove \(asked.person.name)", role: .destructive) {
                model.remove(asked.person)
            }
        } message: { asked in
            Text(Self.consequence(asked))
        }
        // Their recordings go for good, with their journal.
        .dialogSeverity(.critical)
    }

    /// "Remove Sam?"
    static func question(_ asked: Removing) -> String {
        "Remove \(asked.person.name)?"
    }

    /// What goes, and that it goes for good: their practice, and the takes
    /// they recorded, counted, which are deleted outright, never to the
    /// Trash; and, unless they recorded none, how to keep them all first,
    /// step by step: from closing Settings, where Share Practice Report is
    /// dimmed, to a span from before they started, as the report sheet
    /// opens on This Week, which would keep only that week's.
    static func consequence(_ asked: Removing) -> String {
        let name = asked.person.name
        let practice =
            switch asked.takes {
            case nil: "practice sessions, goals, journal and recorded takes"
            case 0: "practice sessions, goals and journal"
            case 1: "practice sessions, goals, journal and one recorded take"
            case let takes?: "practice sessions, goals, journal and \(takes) recorded takes"
            }
        let gone = "\(name)'s \(practice) are deleted from this Mac, and can't be brought back."
        guard asked.takes != 0 else { return gone }
        return gone + " To keep \(name)'s recordings, close Settings, then choose File › Who's "
            + "Practicing › \(name) and File › Share Practice Report. Select “Days I Choose”, set "
            + "From to any day before \(name) started, and click Save Report."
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

/// The Remove question's words in a plain view: a dialog presented in a
/// preview crashes the preview's host. Sam, with `takes` recorded.
@MainActor
private func removeWords(takes: Int?) -> some View {
    let asked = PeopleSettingsView.Removing(
        person: Person(name: "Sam", role: .student, color: "blue"), takes: takes)
    return VStack(spacing: 8) {
        Text(PeopleSettingsView.question(asked)).font(.headline)
        Text(PeopleSettingsView.consequence(asked))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
    .frame(width: 260)
    .padding(20)
}

#Preview("Remove, with 12 recorded takes") {
    removeWords(takes: 12)
}

#Preview("Remove, with no takes") {
    removeWords(takes: 0)
}

#Preview("Remove, the takes not counted") {
    removeWords(takes: nil)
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
