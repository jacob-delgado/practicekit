import Foundation
import Journal
import PracticeVocabulary

extension UserDefaults {
    /// Settings for previews, emptied the first time a preview uses them
    /// in a preview host: a preview never shows the pedals assigned in the
    /// Debug app `just run` opens, and what a live preview changes stays
    /// out of that app's settings. A preview that shows settings writes the ones it
    /// shows, since another preview in the same host may have left some.
    @MainActor static let previews: UserDefaults = {
        let name = "PracticeKit.Previews"
        guard let defaults = UserDefaults(suiteName: name) else {
            preconditionFailure(
                "A suite is refused only when named for the app or the global domain; \(name) is neither."
            )
        }
        defaults.removePersistentDomain(forName: name)
        return defaults
    }()
}

extension PedalsModel {
    /// Pedals assigned as `map` says, Sam's, kept in a journal in memory.
    static func preview(_ map: ControllerMap) -> PedalsModel {
        let model = PedalsModel()
        let library = PreviewLibrary.empty()
        if let sam = library.person {
            library.problems.attempt(.notSaved("the preview's pedals")) {
                for (trigger, action) in map.actions {
                    try library.journal.assign(trigger, to: action, for: sam)
                }
                for (key, action) in map.keys {
                    try library.journal.assign(key, to: action, for: sam)
                }
            }
        }
        model.bind(to: library.journal, problems: library.problems)
        model.use(person: library.person)
        return model
    }
}

extension PreferencesModel {
    /// The preferences of `library`'s person, as `changing` leaves the
    /// defaults, kept in its journal in memory.
    static func preview(
        _ library: PreviewLibrary,
        changing change: @escaping (inout Person.Preferences) -> Void = { _ in }
    ) -> PreferencesModel {
        let model = PreferencesModel()
        if let person = library.person {
            library.problems.attempt(.notSaved("the preview's settings")) {
                try library.journal.updatePreferences(of: person, at: .now, change)
            }
        }
        model.bind(to: library.journal, problems: PreferencesSaying(problems: library.problems))
        model.take(.building, toward: library.person)
        return model
    }
}

extension PeopleModel {
    /// `library`'s people, `others` added after its person, kept in the
    /// previews' settings: its person practicing, or the one named
    /// `practicing`.
    static func preview(
        _ library: PreviewLibrary, adding others: [String] = [], practicing: String? = nil
    ) -> PeopleModel {
        library.problems.attempt(.notSaved("the preview's people")) {
            for name in others { _ = try library.journal.addPerson(named: name, role: .student) }
        }
        let people = PeopleModel(
            journal: library.journal, removedTakes: PreviewLibrary.removedTakes,
            problems: library.problems, defaults: .previews)
        if let chosen = people.people.first(where: { $0.name == practicing }) {
            people.choose(chosen)
        }
        return people
    }
}
