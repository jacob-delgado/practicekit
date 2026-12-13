import Foundation
import Theory

/// The Theory page's view each person last chose, Keys or Modes, kept in
/// the app's settings by the person's ID, as their pedals and second
/// sittings are: where the page was left is this Mac's, not a fact of
/// practice for the journal, a backup or a report.
public struct TheoryViewChoices {
    private let defaults: UserDefaults
    private static let prefix = "theoryView-"

    /// The choices kept in `defaults`.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The view the page opens on for `person`: the one they last chose,
    /// or with none, `path`, the chapter of the lesson they are on.
    public func opening(
        for person: UUID?, onPath path: TheoryLesson.Chapter
    )
        -> TheoryLesson.Chapter
    {
        guard let person, let kept = defaults.string(forKey: Self.key(person)) else { return path }
        return TheoryLesson.Chapter(rawValue: kept) ?? path
    }

    /// Keeps `chapter` as the view `person` last chose.
    public func keep(_ chapter: TheoryLesson.Chapter, for person: UUID) {
        defaults.set(chapter.rawValue, forKey: Self.key(person))
    }

    /// Forgets the view `person` chose: they were removed.
    public func forget(_ person: UUID) {
        defaults.removeObject(forKey: Self.key(person))
    }

    private static func key(_ person: UUID) -> String { prefix + person.uuidString }
}
