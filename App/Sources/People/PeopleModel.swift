import Foundation
import Journal
import Library
import Observation

/// Who is practicing on this Mac, and who is practicing now.
@MainActor
@Observable
final class PeopleModel {
    static let currentKey = "currentPersonID"

    private(set) var people: [Person] = []
    private(set) var current: Person?
    /// What each person lets PracticeKit look up online, by their ID; a
    /// person not here hasn't been asked yet.
    private var choices: [UUID: OnlineChoice] = [:]
    var isAdding = false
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

    /// Switches to `person`, remembered across launches.
    func choose(_ person: Person) {
        current = person
        defaults.set(person.id.uuidString, forKey: Self.currentKey)
    }

    /// Whether anyone can be added: not without the journal they're kept in.
    var canAdd: Bool { journal != nil }

    /// Adds a person and switches to them.
    func add(name: String, role: Person.Role) {
        guard let journal else { return }
        let name = name.trimmingCharacters(in: .whitespaces)
        problems.attempt(.couldNot("add \(name)")) { [self] in
            let person = try journal.addPerson(named: name, role: role)
            load()
            choose(person)
            changed()
        }
    }

    /// Changes `person`'s name and role.
    func update(_ person: Person, name: String, role: Person.Role) {
        guard let journal else { return }
        let name = name.trimmingCharacters(in: .whitespaces)
        problems.attempt(.notSaved("the change to \(person.name)", of: person.id)) { [self] in
            person.name = name
            person.role = role
            try journal.save()
            changed()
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

    /// Keeps `person`'s choice of what to look up online.
    func setLookups(_ choice: OnlineChoice, for person: Person) {
        guard let journal else { return }
        let date = Date.now
        let what = "what \(person.name) lets PracticeKit look up online"
        problems.attempt(.notSaved(what, of: person.id)) { [self] in
            try journal.setOnlineLookups(
                coverArt: choice.coverArt, lyrics: choice.lyrics, for: person, at: date)
            choices[person.id] = choice
            changed()
        }
    }

    /// Removes `person` and everything that is theirs. The last person stays;
    /// removing the one practicing switches to the first left.
    func remove(_ person: Person) {
        guard let journal, people.count > 1 else { return }
        let wasCurrent = current?.id == person.id
        // Their session, if one is on, ends (and is saved) first.
        NotificationCenter.default.post(name: .personWillBeRemoved, object: person.id)
        problems.attempt(.couldNot("remove \(person.name)")) { [self] in
            try journal.remove(person)
            load()
            if wasCurrent, let first = people.first { choose(first) }
            changed()
        }
    }

    /// Tells the other windows' person menus to read the people again.
    private func changed() {
        NotificationCenter.default.post(name: .peopleChanged, object: self)
    }

    /// Whether this window's session holds its person: set while one runs.
    /// Ending it reads the people again, taking up any change made meanwhile.
    var isHeld = false {
        didSet { if oldValue, !isHeld { reload() } }
    }

    /// Reads the people again after another window changed them.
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
        // A window mid-session keeps its person; another window's choice
        // waits until the session ends.
        if isHeld, let held = people.first(where: { $0.id == current?.id }) {
            current = held
            return
        }
        let saved = defaults.string(forKey: Self.currentKey)
        current = people.first { $0.id.uuidString == saved } ?? people.first
    }

    /// The Mac user's first name, for the first profile.
    static func firstName() -> String {
        NSFullUserName().split(separator: " ").first.map(String.init) ?? "Me"
    }
}

extension Notification.Name {
    /// People were added, changed or removed (in Settings or another window).
    static let peopleChanged = Notification.Name("PracticeKitPeopleChanged")
    /// A person is about to be removed (their id is the object): their
    /// session, if one is on, ends first.
    static let personWillBeRemoved = Notification.Name("PracticeKitPersonWillBeRemoved")
}
