import Foundation
import Journal
import Library

/// Where the preferences say a read or save that failed: the library's
/// banner, as the person's own, with Try Again. A failed save is named
/// for its setting, so a later save of the same setting replaces it and
/// Try Again never undoes a newer change.
@MainActor
struct PreferencesSaying: PreferencesProblems {
    let problems: LibraryProblems

    func attempt(
        saving field: PartialKeyPath<Person.Preferences>, of person: Person,
        _ write: @escaping @MainActor () throws -> Void
    ) {
        let setting = Setting(person: person.id, field: field)
        problems.owned(by: LibraryProblems.Owner(person))
            .attempt(.notSaved(Self.words(for: field), of: setting), write)
    }

    func read(
        of person: Person, readAgain: @escaping @MainActor () -> Void,
        _ read: @MainActor () throws -> Person.Preferences
    ) -> Person.Preferences? {
        problems.owned(by: LibraryProblems.Owner(person))
            .read(.notRead("your settings"), readAgain: readAgain, read)
    }

    /// One of a person's settings, as a failed save names it.
    private struct Setting: Hashable {
        let person: UUID
        let field: PartialKeyPath<Person.Preferences>
    }

    /// The setting `field`, as the banner names it, by the words its
    /// control shows.
    private static func words(for field: PartialKeyPath<Person.Preferences>) -> String {
        named[field] ?? "your settings"
    }

    private static let named: [PartialKeyPath<Person.Preferences>: String] = [
        \.appearance: "your appearance",
        \.guitarInput: "your guitar input",
        \.playsStepChime: "your step chime",
        \.plansBreaks: "your breaks in long sessions",
        \.opensOnTuner: "whether PracticeKit opens on the tuner for you",
    ]
}
