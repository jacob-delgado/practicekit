import Foundation
import Journal
import Observation

/// Who is practicing on this Mac, and who is practicing now.
@MainActor
@Observable
final class PeopleModel {
    static let currentKey = "currentPersonID"

    private(set) var people: [Person] = []
    private(set) var current: Person? {
        didSet { readCurrentLookups() }
    }
    /// What the person practicing lets PracticeKit look up online.
    private(set) var currentLookups = OnlineChoice()
    private(set) var problem: String?
    var isAdding = false
    private let journal: Journal?

    init(journal: Journal?) {
        self.journal = journal
        load()
    }

    /// Switches to `person`, remembered across launches.
    func choose(_ person: Person) {
        current = person
        UserDefaults.standard.set(person.id.uuidString, forKey: Self.currentKey)
    }

    /// Adds a person and switches to them.
    func add(name: String, role: Person.Role) {
        guard let journal else { return }
        do {
            let person = try journal.addPerson(
                named: name.trimmingCharacters(in: .whitespaces), role: role)
            people = try journal.people()
            choose(person)
            changed()
        } catch {
            problem = "\(name) could not be added. Try again."
        }
    }

    /// Changes `person`'s name and role.
    func update(_ person: Person, name: String, role: Person.Role) {
        guard let journal else { return }
        person.name = name.trimmingCharacters(in: .whitespaces)
        person.role = role
        do {
            try journal.save()
            changed()
        } catch {
            problem = "\(name) could not be saved. Try again."
        }
    }

    /// What `person` lets PracticeKit look up online; nil until they're asked.
    func lookups(for person: Person) -> OnlineChoice? {
        guard let choice = try? journal?.onlineLookups(for: person) else { return nil }
        return OnlineChoice(coverArt: choice.coverArt, lyrics: choice.lyrics)
    }

    /// Keeps `person`'s choice of what to look up online.
    func setLookups(_ choice: OnlineChoice, for person: Person) {
        do {
            try journal?.setOnlineLookups(
                coverArt: choice.coverArt, lyrics: choice.lyrics, for: person, at: .now)
            readCurrentLookups()
            changed()
        } catch {
            problem = "\(person.name)'s choice could not be saved. Try again."
        }
    }

    private func readCurrentLookups() {
        currentLookups = current.flatMap(lookups(for:)) ?? OnlineChoice()
    }

    /// Removes `person` and everything that is theirs. The last person stays;
    /// removing the one practicing switches to the first left.
    func remove(_ person: Person) {
        guard let journal, people.count > 1 else { return }
        let wasCurrent = current?.id == person.id
        // Their session, if one is on, ends (and is saved) first.
        NotificationCenter.default.post(name: .personWillBeRemoved, object: person.id)
        do {
            try journal.remove(person)
            people = try journal.people()
            if wasCurrent, let first = people.first { choose(first) }
            changed()
        } catch {
            problem = "\(person.name) could not be removed. Try again."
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
        readCurrentLookups()
    }

    private func load() {
        guard let journal else {
            problem = "The journal could not be opened."
            return
        }
        do {
            people = try journal.peopleAddingFirst(named: Self.firstName())
            // A window mid-session keeps its person; another window's
            // choice waits until the session ends.
            if isHeld, let held = people.first(where: { $0.id == current?.id }) {
                current = held
                return
            }
            let saved = UserDefaults.standard.string(forKey: Self.currentKey)
            current = people.first { $0.id.uuidString == saved } ?? people.first
        } catch {
            problem = "The journal could not be read."
        }
    }

    /// The Mac user's first name, for the first profile.
    private static func firstName() -> String {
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
