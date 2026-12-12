import Journal
import Library
import SongTempo
import SwiftUI

/// "Who's practicing?": the current person, and a popover to switch to
/// another profile or add one (docs/design.md, *Sidebar*). A popover of
/// buttons rather than a menu: SwiftUI's menu button fails the
/// accessibility audit's action check.
struct PersonMenu: View {
    let model: PeopleModel
    /// Asks for a person to add, in this window.
    let add: () -> Void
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
                // Primary, as a borderless button's gray is faint at body
                // size; dimmed while switching waits for the session.
                Text(model.current?.name ?? "Nobody").lineLimit(1)
                    .foregroundStyle(model.isLocked ? HierarchicalShapeStyle.secondary : .primary)
                Image(systemName: "chevron.down").font(.caption).accessibilityHidden(true)
            }
        }
        .buttonStyle(.borderless)
        // A session open in any window: switching waits until it closes.
        .disabled(model.isLocked)
        .help(model.isLocked ? "Switch who's practicing once the session is over" : "")
        .accessibilityLabel("Who's practicing: \(model.current?.name ?? "nobody")")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            chooser
        }
        // The sheet opens once the popover has gone: opening both at once
        // leaves the accessibility tree inconsistent.
        .onChange(of: isOpen) { _, open in
            if !open, addsWhenClosed {
                addsWhenClosed = false
                add()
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
    @Environment(\.self) private var environment

    var body: some View {
        let fill = Self.color(person?.color)
        Text(person?.name.first.map(String.init) ?? "?")
            .font(.caption.bold())
            .foregroundStyle(Self.ink(on: fill.resolve(in: environment)))
            .frame(width: 22, height: 22)
            .background(fill, in: .circle)
            .accessibilityHidden(true)
    }

    /// Black or white, whichever reads better on `fill` as it is drawn now
    /// (light or dark, more contrast or not): white on the system green,
    /// orange or teal falls under 3:1, and the better of the two is always
    /// at least 4.5:1.
    private static func ink(on fill: Color.Resolved) -> Color {
        let components = [fill.linearRed, fill.linearGreen, fill.linearBlue].map {
            Double(min(max($0, 0), 1))
        }
        // WCAG's relative luminance; above this, black contrasts more
        // than white.
        let luminance = 0.2126 * components[0] + 0.7152 * components[1] + 0.0722 * components[2]
        return luminance > 0.179 ? .black : .white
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
    /// What saving the name typed does that isn't plain, if anything.
    let note: (String) -> String?
    let save: (String, Person.Role) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var role: Person.Role

    init(
        title: String, action: String, name: String = "", role: Person.Role = .student,
        note: @escaping (String) -> String? = { _ in nil },
        save: @escaping (String, Person.Role) -> Void
    ) {
        self.title = title
        self.action = action
        self.note = note
        self.save = save
        _name = State(initialValue: name)
        _role = State(initialValue: role)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.bold())
            Form {
                LabeledContent("Name") {
                    TextField("Name", text: $name, prompt: Text("First name or nickname"))
                        .labelsHidden()
                }
                Picker("Role", selection: $role) {
                    Text("Student: practices and keeps a journal").tag(Person.Role.student)
                    Text("Teacher: reads each student's journal and comments on it")
                        .tag(Person.Role.teacher)
                }
                .pickerStyle(.radioGroup)
            }
            if let note = note(name) {
                Text(note).fixedSize(horizontal: false, vertical: true)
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

/// The menu as the sidebar's top shows it.
@MainActor
private func menuPreview(_ model: PeopleModel) -> some View {
    PersonMenu(model: model) {}
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(width: 240, alignment: .leading)
}

#Preview("Sam practicing") {
    menuPreview(.preview())
}

#Preview("Locked: a session is on") {
    let people = PeopleModel.preview()
    people.sessionOpened(in: SessionFlow(journal: nil, corrector: TempoCorrector(journal: nil)))
    return menuPreview(people)
}

#Preview("A long name") {
    menuPreview(.preview(["Alexandra Montgomery-Whitfield"]))
}

#Preview("Nobody: the journal didn't open") {
    menuPreview(PeopleModel(journal: nil, problems: LibraryProblems(), defaults: .previews))
}

/// An avatar in each color a person can have, and nobody's.
@MainActor
private var everyAvatar: some View {
    HStack {
        Avatar(person: nil)
        ForEach(Person.colors, id: \.self) { color in
            Avatar(person: Person(name: "Sam", role: .student, color: color))
        }
    }
    .padding()
}

#Preview("Avatars, every color") {
    everyAvatar
}

#Preview("Avatars, every color, dark") {
    everyAvatar
        .background(.background)
        .preferredColorScheme(.dark)
}

#Preview("Add a Person: no name yet") {
    PersonSheet(title: "Add a Person", action: "Add") { _, _ in }
}

#Preview("Add a Person while a session is on") {
    let people = PeopleModel.preview()
    people.sessionOpened(in: SessionFlow(journal: nil, corrector: TempoCorrector(journal: nil)))
    return PersonSheet(
        title: "Add a Person", action: "Add", name: "Alex", note: people.addingNote(for:)
    ) { _, _ in }
}

#Preview("Edit a teacher") {
    PersonSheet(
        title: "Edit Ms. Rivera", action: "Save", name: "Ms. Rivera", role: .teacher
    ) { _, _ in }
}
