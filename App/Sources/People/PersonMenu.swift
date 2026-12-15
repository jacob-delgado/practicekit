import Journal
import Library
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
                // size.
                Text(model.current?.name ?? "Nobody").lineLimit(1)
                    .foregroundStyle(.primary)
                Image(systemName: "chevron.down").font(.caption).accessibilityHidden(true)
            }
        }
        .buttonStyle(.borderless)
        // Open while a session holds who's practicing, to say what's left
        // to do and show the session: dimmed, it said neither.
        .help(model.whyHeld ?? "")
        .accessibilityLabel("Who's practicing: \(model.current?.name ?? "nobody")")
        .accessibilityValue(model.whyHeld ?? "")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            PersonChooser(model: model) {
                isOpen = false
            } add: {
                addsWhenClosed = true
                isOpen = false
            }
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
}

/// The person menu's popover: who's practicing, to choose another or add
/// one, and while a session holds who's practicing, what's left to do and
/// the way to the session.
private struct PersonChooser: View {
    let model: PeopleModel
    /// Closes the popover.
    let close: () -> Void
    /// Closes the popover to ask for a person to add.
    let add: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Who's practicing?").font(.headline).padding(.bottom, 4)
            if let whyHeld = model.whyHeld {
                held(whyHeld)
            }
            ForEach(model.people) { person in
                Button {
                    model.choose(person)
                    close()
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
                .disabled(model.hold != nil)
            }
            Divider().padding(.vertical, 4)
            Button("Add a Person…", action: add)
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
        // Named for VoiceOver to say what opened: SwiftUI leaves a
        // popover's own window without a name.
        .background(WindowReader { $0.setAccessibilityLabel("Who's practicing") })
    }

    /// What's left to do while a session holds who's practicing, and the
    /// way to the session.
    private func held(_ why: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(why)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 260, alignment: .leading)
            Button("Show Session") {
                close()
                model.showSession()
            }
        }
        .padding(.bottom, 4)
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
    /// Whom the sheet is for.
    enum Purpose {
        /// Someone new, who has written nothing yet.
        case adding
        /// Someone here, whose name and role may change.
        case editing(name: String)
    }

    let purpose: Purpose
    /// What saving the name typed does that isn't plain, if anything.
    let note: (String) -> String?
    let save: (String, Person.Role) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var role: Person.Role

    /// Adds someone, the name `typed` so far; `note` says what adding
    /// the name typed does that isn't plain.
    init(
        adding typed: String = "", note: @escaping (String) -> String? = { _ in nil },
        save: @escaping (String, Person.Role) -> Void
    ) {
        self.init(purpose: .adding, name: typed, role: .student, note: note, save: save)
    }

    /// Edits the person `name`, who has `role`.
    init(editing name: String, role: Person.Role, save: @escaping (String, Person.Role) -> Void) {
        self.init(
            purpose: .editing(name: name), name: name, role: role, note: { _ in nil }, save: save)
    }

    private init(
        purpose: Purpose, name: String, role: Person.Role, note: @escaping (String) -> String?,
        save: @escaping (String, Person.Role) -> Void
    ) {
        self.purpose = purpose
        self.note = note
        self.save = save
        _name = State(initialValue: name)
        _role = State(initialValue: role)
    }

    private var title: String {
        switch purpose {
        case .adding: "Add a Person"
        case .editing(let name): "Edit \(name)"
        }
    }

    private var action: String {
        switch purpose {
        case .adding: "Add"
        case .editing: "Save"
        }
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
                    Text("Student").tag(Person.Role.student)
                    Text("Teacher").tag(Person.Role.teacher)
                }
                .pickerStyle(.radioGroup)
                // As wide as the form and as tall as the longer role's
                // line, whichever role, so nothing moves as it changes.
                ZStack(alignment: .topLeading) {
                    ForEach(Person.Role.allCases, id: \.self) { each in
                        Text(Self.says(each, purpose))
                            .opacity(each == role ? 1 : 0)
                            .accessibilityHidden(each != role)
                    }
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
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

extension PersonSheet {
    /// What `role` does, reports and replies among it, and that nothing
    /// here is private: there's no lock, so anyone at the Mac can choose
    /// anyone. Edited, what a new role keeps.
    fileprivate static func says(_ role: Person.Role, _ purpose: Purpose) -> String {
        let does =
            switch role {
            case .student:
                "A student practices and keeps a journal, which a teacher here can read and "
                    + "comment on."
            case .teacher:
                "A teacher reads each student's journal here and comments on it, and keeps a "
                    + "journal too. A student's recorded takes are theirs alone: to hear them, "
                    + "have the student share a report, or choose the student in Who's "
                    + "Practicing. A teacher on another Mac needs no one added here: the "
                    + "student shares a report, and the teacher sends a reply."
            }
        let said = does + " Anyone using this Mac can switch to any person."
        return switch purpose {
        case .adding: said
        case .editing:
            said + " Changing the role keeps every journal entry and comment already written."
        }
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

#Preview("Chooser: Sam practicing, Alex too") {
    PersonChooser(model: .preview(["Sam", "Alex"]), close: {}, add: {})
}

#Preview("Chooser held: a session is on") {
    PersonChooser(model: .preview(["Sam", "Alex"], held: .running), close: {}, add: {})
}

#Preview("Chooser held: the session's summary shows") {
    PersonChooser(model: .preview(["Sam", "Alex"], held: .summaryShowing), close: {}, add: {})
}

#Preview("Chooser held, dark") {
    PersonChooser(model: .preview(["Sam", "Alex"], held: .running), close: {}, add: {})
        .background(.background)
        .preferredColorScheme(.dark)
}

#Preview("A long name") {
    menuPreview(.preview(["Alexandra Montgomery-Whitfield"]))
}

#Preview("Nobody: the journal didn't open") {
    menuPreview(
        PeopleModel(
            journal: nil, removedTakes: PreviewLibrary.removedTakes, problems: LibraryProblems(),
            defaults: .previews))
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
    PersonSheet { _, _ in }
}

#Preview("Add a Person while a session is on") {
    let people = PeopleModel.preview(held: .running)
    return PersonSheet(adding: "Alex", note: people.addingNote(for:)) { _, _ in }
}

#Preview("Edit a teacher") {
    PersonSheet(editing: "Ms. Rivera", role: .teacher) { _, _ in }
}
