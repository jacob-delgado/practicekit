import Foundation
import Journal
import Library
import Observation

/// Who is practicing on this Mac, and who is practicing now: one for the
/// app, so every window and Settings practice as the same person.
@MainActor
@Observable
final class PeopleModel {
    static let currentKey = "currentPersonID"

    private(set) var people: [Person] = []
    private(set) var current: Person?
    /// What each person lets PracticeKit look up online, by their ID; a
    /// person not here hasn't been asked yet.
    private var choices: [UUID: OnlineChoice] = [:]
    /// The windows with a session open, from Start until its summary
    /// closes, by their session flow: while any is, who's practicing stays
    /// put in every window.
    private var sessionsOpen: Set<ObjectIdentifier> = []
    private let journal: Journal?
    private let problems: LibraryProblems
    /// Where the person practicing is remembered across launches.
    private let defaults: UserDefaults

    /// The people of `journal`, whose reads and saves that fail `problems`
    /// says, remembering who is practicing in `defaults`: a preview's own,
    /// so a click in it never changes who practices in the app.
    init(journal: Journal?, problems: LibraryProblems, defaults: UserDefaults = .standard) {
        self.journal = journal
        self.problems = problems
        self.defaults = defaults
        load()
    }

    /// What the person practicing lets PracticeKit look up online: nothing
    /// until they're asked.
    var currentLookups: OnlineChoice {
        current.flatMap { choices[$0.id] } ?? OnlineChoice()
    }

    /// Switches to `person`, remembered across launches; not while a
    /// session is open, when nothing waits to switch later.
    func choose(_ person: Person) {
        guard !isLocked else { return }
        remember(person)
        current = person
    }

    private func remember(_ person: Person) {
        defaults.set(person.id.uuidString, forKey: Self.currentKey)
    }

    /// Whether a session is open in any window, its summary included:
    /// switching waits until it closes.
    var isLocked: Bool { !sessionsOpen.isEmpty }

    /// `flow`'s window started a session: who's practicing stays until its
    /// summary closes, which saves what it marks for them.
    func sessionOpened(in flow: SessionFlow) {
        sessionsOpen.insert(ObjectIdentifier(flow))
    }

    /// `flow`'s window closed its session's summary, or is closing.
    func sessionClosed(in flow: SessionFlow) {
        sessionsOpen.remove(ObjectIdentifier(flow))
    }

    /// Whether anyone can be added: not without the journal they're kept in.
    var canAdd: Bool { journal != nil }

    /// Adds a person and switches to them. While a session is open they
    /// are only added, for the person menu once it's over, as
    /// ``addingNote(for:)`` says where they're added.
    func add(name: String, role: Person.Role) {
        guard let journal else { return }
        let name = name.trimmingCharacters(in: .whitespaces)
        problems.attempt(.couldNot("add \(name)")) { [self] in
            let person = try journal.addPerson(named: name, role: role)
            load()
            choose(person)
        }
    }

    /// What adding `name` does while a session is open, said where they're
    /// added: nil when no session is.
    func addingNote(for name: String) -> String? {
        guard isLocked, let current else { return nil }
        let name = name.trimmingCharacters(in: .whitespaces)
        let added = name.isEmpty ? "the person you add" : name
        return "\(current.name)'s session is on, so \(added) won't be chosen yet. "
            + "Choose them from the person menu once it's over."
    }

    /// Changes `person`'s name and role.
    func update(_ person: Person, name: String, role: Person.Role) {
        guard let journal else { return }
        let name = name.trimmingCharacters(in: .whitespaces)
        problems.attempt(.notSaved("the change to \(person.name)", of: person.id)) {
            person.name = name
            person.role = role
            try journal.save()
        }
    }

    /// Keeps the choice of the person practicing, if anyone is.
    func setCurrentLookups(_ choice: OnlineChoice) {
        if let current { setLookups(choice, for: current) }
    }

    /// What `person` lets PracticeKit look up online; nil until they're asked.
    func lookups(for person: Person) -> OnlineChoice? {
        choices[person.id]
    }

    /// Keeps `person`'s choice of what to look up online; nothing for
    /// someone removed, whose choices went with them.
    func setLookups(_ choice: OnlineChoice, for person: Person) {
        guard let journal, people.contains(where: { $0.id == person.id }) else { return }
        let date = Date.now
        let what = "what \(person.name) lets PracticeKit look up online"
        problems.attempt(.notSaved(what, of: person.id)) { [self] in
            try journal.setOnlineLookups(
                coverArt: choice.coverArt, lyrics: choice.lyrics, for: person, at: date)
            choices[person.id] = choice
        }
    }

    /// Removes `person` and everything that is theirs. The last person stays;
    /// removing the one practicing switches to the first left at once: their
    /// sessions end first, so there is no one to wait for.
    func remove(_ person: Person) {
        guard let journal, people.count > 1 else { return }
        let id = person.id
        let wasCurrent = current?.id == id
        // Their session, if one is on, ends (and is saved) first.
        NotificationCenter.default.post(name: .personWillBeRemoved, object: id)
        problems.attempt(.couldNot("remove \(person.name)")) { [self] in
            try journal.remove(person)
            // Gone from the list as soon as the removal is saved, so a read
            // of the people that fails next can't list or choose them.
            people.removeAll { $0.id == id }
            choices[id] = nil
            if wasCurrent, let first = people.first {
                remember(first)
                current = first
            }
            load()
        }
    }

    /// Reads the people again after the journal changed without this
    /// model: a backup restored, or a reply taken in.
    func reload() {
        load()
    }

    /// Reads the people, and what each lets PracticeKit look up online. A
    /// journal that didn't open has said so already.
    private func load() {
        guard let journal else { return }
        problems.attempt(.notRead("the people who practice here")) { [self] in
            try load(from: journal)
        }
    }

    private func load(from journal: Journal) throws {
        let everyone = try journal.peopleAddingFirst(named: Self.firstName())
        var choices: [UUID: OnlineChoice] = [:]
        for person in everyone {
            if let choice = try journal.onlineLookups(for: person) {
                choices[person.id] = OnlineChoice(coverArt: choice.coverArt, lyrics: choice.lyrics)
            }
        }
        people = everyone
        self.choices = choices
        // Who's practicing stays while they're here; the one remembered
        // from the last launch only when nobody is yet.
        let saved = defaults.string(forKey: Self.currentKey)
        current =
            people.first { $0.id == current?.id }
            ?? people.first { $0.id.uuidString == saved } ?? people.first
    }

    /// The Mac user's first name, for the first profile.
    static func firstName() -> String {
        NSFullUserName().split(separator: " ").first.map(String.init) ?? "Me"
    }
}

extension Notification.Name {
    /// A person is about to be removed (their id is the object): their
    /// session, if one is on, ends first.
    static let personWillBeRemoved = Notification.Name("PracticeKitPersonWillBeRemoved")
}

/// People as previews show them.
extension PeopleModel {
    /// The people of a journal kept in memory, `names` in order, each a
    /// `role`, the first practicing; nobody when the journal can't be made.
    /// Who practices is kept in the previews' settings, apart from the
    /// app's.
    static func preview(_ names: [String] = ["Sam"], role: Person.Role = .student) -> PeopleModel {
        let problems = LibraryProblems()
        do {
            let journal = try Journal(url: nil)
            for name in names { _ = try journal.addPerson(named: name, role: role) }
            return PeopleModel(journal: journal, problems: problems, defaults: .previews)
        } catch {
            // Nobody is practicing then, which the preview shows.
            return PeopleModel(journal: nil, problems: problems, defaults: .previews)
        }
    }
}
