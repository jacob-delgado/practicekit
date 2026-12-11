import Journal
import Library
import SwiftUI

/// "Who's practicing?": the current person, and a popover to switch to
/// another profile or add one (docs/design.md, *Sidebar*). A popover of
/// buttons rather than a menu: SwiftUI's menu button fails the
/// accessibility audit's action check.
struct PersonMenu: View {
    @Bindable var model: PeopleModel
    /// Whether a session is on: switching waits until it stops.
    var isLocked = false
    @State private var isOpen = false
    @State private var addsWhenClosed = false

    var body: some View {
        Button {
            isOpen = true
        } label: {
            HStack(spacing: 8) {
                Avatar(person: model.current)
                // One line, however long the name: the toolbar has no room
                // for two, and the full name is in the label and the chooser.
                Text(model.current?.name ?? "Nobody").lineLimit(1)
                Image(systemName: "chevron.down").font(.caption).accessibilityHidden(true)
            }
        }
        .buttonStyle(.borderless)
        .disabled(isLocked)
        .help(isLocked ? "Stop the session to switch who's practicing" : "")
        .accessibilityLabel("Who's practicing: \(model.current?.name ?? "nobody")")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            chooser
        }
        // The sheet opens once the popover has gone: opening both at once
        // leaves the accessibility tree inconsistent.
        .onChange(of: isOpen) { _, open in
            if !open, addsWhenClosed {
                addsWhenClosed = false
                model.isAdding = true
            }
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Who's practicing?").font(.headline).padding(.bottom, 4)
            ForEach(model.people) { person in
                Button {
                    model.choose(person)
                    isOpen = false
                } label: {
                    HStack {
                        Avatar(person: person)
                        Text(person.role == .teacher ? "\(person.name) (teacher)" : person.name)
                        Spacer()
                        if model.current?.id == person.id {
                            Image(systemName: "checkmark").accessibilityLabel("Current")
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            Divider().padding(.vertical, 4)
            Button("Add a Person…") {
                addsWhenClosed = true
                isOpen = false
            }
            .buttonStyle(.plain)
            .disabled(!model.canAdd)
            if !model.canAdd {
                Text(
                    "The practice journal didn't open, so no one can be added. Quit and open PracticeKit again."
                )
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 260, alignment: .leading)
            }
        }
        .padding(12)
        .frame(minWidth: 220)
    }
}

/// A person's initial in their color.
struct Avatar: View {
    let person: Person?

    var body: some View {
        Text(person?.name.first.map(String.init) ?? "?")
            .font(.caption.bold())
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(Self.color(person?.color), in: .circle)
            .accessibilityHidden(true)
    }

    static func color(_ name: String?) -> Color {
        switch name {
        case "green": .green
        case "orange": .orange
        case "pink": .pink
        case "purple": .purple
        case "teal": .teal
        default: .blue
        }
    }
}

/// Asks for a person's name and role: a new person, or one being edited.
struct PersonSheet: View {
    let title: String
    let action: String
    let save: (String, Person.Role) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var role: Person.Role

    init(
        title: String, action: String, name: String = "", role: Person.Role = .student,
        save: @escaping (String, Person.Role) -> Void
    ) {
        self.title = title
        self.action = action
        self.save = save
        _name = State(initialValue: name)
        _role = State(initialValue: role)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.bold())
            Form {
                LabeledContent("Name") {
                    TextField("Name", text: $name, prompt: Text("Sam"))
                        .labelsHidden()
                }
                Picker("Role", selection: $role) {
                    Text("Student: practices and keeps a journal").tag(Person.Role.student)
                    Text("Teacher: reads students' journals and comments").tag(Person.Role.teacher)
                }
                .pickerStyle(.radioGroup)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(action) {
                    save(name, role)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

/// The people of a journal kept in memory, `names` in order, the first
/// practicing; nobody when the journal can't be made. Who practices is
/// kept in the previews' settings, apart from the app's.
@MainActor
private func people(_ names: [String] = ["Sam"]) -> PeopleModel {
    let problems = LibraryProblems()
    do {
        let journal = try Journal(url: nil)
        for name in names { _ = try journal.addPerson(named: name, role: .student) }
        return PeopleModel(journal: journal, problems: problems, defaults: .previews)
    } catch {
        // The menu then says nobody is practicing, which the picture shows.
        return PeopleModel(journal: nil, problems: problems, defaults: .previews)
    }
}

/// The menu as the sidebar's top shows it.
@MainActor
private func menuPreview(_ model: PeopleModel, isLocked: Bool = false) -> some View {
    PersonMenu(model: model, isLocked: isLocked)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(width: 240, alignment: .leading)
}

#Preview("Sam practicing") {
    menuPreview(people())
}

#Preview("Locked: a session is on") {
    menuPreview(people(), isLocked: true)
}

#Preview("A long name") {
    menuPreview(people(["Alexandra Montgomery-Whitfield"]))
}

#Preview("Nobody: the journal didn't open") {
    menuPreview(PeopleModel(journal: nil, problems: LibraryProblems(), defaults: .previews))
}

#Preview("Avatars, every color") {
    HStack {
        Avatar(person: nil)
        ForEach(Person.colors, id: \.self) { color in
            Avatar(person: Person(name: "Sam", role: .student, color: color))
        }
    }
    .padding()
}

#Preview("Add a Person: no name yet") {
    PersonSheet(title: "Add a Person", action: "Add") { _, _ in }
}

#Preview("Edit a teacher") {
    PersonSheet(
        title: "Edit Ms. Rivera", action: "Save", name: "Ms. Rivera", role: .teacher
    ) { _, _ in }
}
