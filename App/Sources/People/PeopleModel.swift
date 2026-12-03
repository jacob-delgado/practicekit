import Foundation
import Journal
import Observation

/// Who is practicing on this Mac, and who is practicing now.
@MainActor
@Observable
final class PeopleModel {
    static let currentKey = "currentPersonID"

    private(set) var people: [Person] = []
    private(set) var current: Person?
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
        } catch {
            problem = "\(name) could not be added. Try again."
        }
    }

    private func load() {
        guard let journal else {
            problem = "The journal could not be opened."
            return
        }
        do {
            people = try journal.peopleAddingFirst(named: Self.firstName())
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
