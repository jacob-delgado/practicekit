import Journal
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
                Text(model.current?.name ?? "Nobody")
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

/// Asks for a person's name and role: a new person, or one being edited,
/// whose profile also holds what they let PracticeKit look up online.
struct PersonSheet: View {
    let title: String
    let action: String
    let save: (String, Person.Role) -> Void
    var saveLookups: (OnlineChoice) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var role: Person.Role
    @State private var lookups: OnlineChoice?

    init(
        title: String, action: String, name: String = "", role: Person.Role = .student,
        lookups: OnlineChoice? = nil, saveLookups: @escaping (OnlineChoice) -> Void = { _ in },
        save: @escaping (String, Person.Role) -> Void
    ) {
        self.title = title
        self.action = action
        self.save = save
        self.saveLookups = saveLookups
        _name = State(initialValue: name)
        _role = State(initialValue: role)
        _lookups = State(initialValue: lookups)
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
                if lookups != nil {
                    Section("Online") {
                        OnlineLookupToggles(choice: lookupsBinding)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(action) {
                    save(name, role)
                    if let lookups { saveLookups(lookups) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: lookups == nil ? 420 : 500)
    }

    private var lookupsBinding: Binding<OnlineChoice> {
        Binding {
            lookups ?? OnlineChoice()
        } set: {
            lookups = $0
        }
    }
}

#Preview {
    Avatar(person: nil)
}
