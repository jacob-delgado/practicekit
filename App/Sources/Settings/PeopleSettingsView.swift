import Journal
import Library
import PracticeVocabulary
import SwiftUI

/// The people who practice on this Mac: add, edit and remove them.
struct PeopleSettingsView: View {
    /// Who's practicing: the library's, shared with every window.
    let model: PeopleModel
    let problems: LibraryProblems
    @State private var isAdding = false
    @State private var editing: Person?
    @State private var removing: Removing?

    /// Someone asked about removing, and how many takes go with them, nil
    /// when they couldn't be counted.
    struct Removing: Identifiable {
        let person: Person
        let takes: Int?
        var id: Person.ID { person.id }
    }

    /// What each person keeps of their own, and why a history may begin
    /// after the update that started a new one: everyone was added again.
    static let whatEachKeeps =
        "Everyone here keeps their own practice history and takes on this Mac, their own "
        + "settings, rigs A to D and pedals, and their own setup of each song: "
        + "\(SongSettings.eachPersonsSetup). A person's history starts when they're added, so it "
        + "may begin after PracticeKit started a new one."

    var body: some View {
        Form {
            Section {
                ForEach(model.people) { person in
                    LabeledContent {
                        HStack {
                            Button("Edit…") { editing = person }
                                .accessibilityLabel("Edit \(person.name)")
                            Button("Remove…") {
                                removing = Removing(
                                    person: person, takes: model.takesRecorded(by: person))
                            }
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
                    Text(Self.whatEachKeeps).foregroundStyle(.primary)
                    Spacer()
                    Button("Add Person…") { isAdding = true }
                }
            }
            LibraryProblemBanner(problems: problems)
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
            removing.map(Self.question) ?? "", isPresented: isConfirming, presenting: removing
        ) { asked in
            Button(Self.answer(asked), role: .destructive) {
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

    /// The button that removes them: "Remove Sam".
    static func answer(_ asked: Removing) -> String {
        "Remove \(asked.person.name)"
    }

    /// What goes, and that it goes for good: their practice history,
    /// goals, setup of each song, settings, rigs and pedals, and the takes
    /// they recorded, counted, which are deleted outright, never to the
    /// Trash; and, unless they recorded none, how to keep them all first,
    /// step by step: from closing Settings, where Share Practice Report is
    /// dimmed, to a span from before they started, as the report sheet
    /// opens on the last 7 days, which would keep only theirs.
    static func consequence(_ asked: Removing) -> String {
        let name = asked.person.name
        let kept = "practice history, goals, setup of each song, settings, rigs"
        let practice =
            switch asked.takes {
            case nil: "\(kept), pedals and recorded takes"
            case 0: "\(kept) and pedals"
            case 1: "\(kept), pedals and one recorded take"
            case let takes?: "\(kept), pedals and \(takes) recorded takes"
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
        problems: library.problems
    )
    .settingsPane()
}

#if DEBUG
    /// The Remove question's words (``AlertWords``): Sam, with `takes`
    /// recorded.
    @MainActor
    private func removeWords(takes: Int?) -> some View {
        let asked = PeopleSettingsView.Removing(
            person: Person(name: "Sam", role: .student, color: "blue"), takes: takes)
        return AlertWords(
            title: PeopleSettingsView.question(asked),
            message: PeopleSettingsView.consequence(asked),
            buttons: [PeopleSettingsView.answer(asked), "Cancel"],
            destructive: PeopleSettingsView.answer(asked), hasDefault: false)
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
#endif

#Preview("One student") {
    peoplePreview(PreviewLibrary.empty())
}

#Preview("A student and a teacher") {
    let library = PreviewLibrary.empty()
    library.problems.attempt(.notSaved("the teacher")) {
        _ = try library.journal.addPerson(named: "Alexandra Montgomery-Rivera", role: .teacher)
    }
    return peoplePreview(library)
}
