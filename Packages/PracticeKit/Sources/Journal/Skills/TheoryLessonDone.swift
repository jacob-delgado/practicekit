import Foundation
import SwiftData

/// A Theory page lesson a person marked done. Named by its person's ID, as
/// ``CardReview`` is, so adding it did not change ``Person``.
@Model
public final class TheoryLessonDone {
    /// The identity.
    public var id = UUID()
    /// Whose lesson: a ``Person/id``.
    public var personID = UUID()
    /// The lesson, by its stable ID.
    public var lessonID = ""
    /// When it was marked done.
    public var doneAt = Date.now

    /// `lessonID` marked done by `personID` at `date`.
    public init(personID: UUID, lessonID: String, at date: Date) {
        self.personID = personID
        self.lessonID = lessonID
        doneAt = date
    }
}

/// Version 14 adds ``TheoryLessonDone``.
public enum JournalSchemaV14: VersionedSchema {
    /// 14.0.0.
    public static let versionIdentifier = Schema.Version(14, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV13.models + [TheoryLessonDone.self]
    }
}

extension Journal {
    /// The Theory lessons `person` has marked done, by ID.
    public func theoryLessonsDone(for person: Person) throws -> Set<String> {
        Set(try lessonsDone(by: person).map(\.lessonID))
    }

    /// Marks `lessonID` done for `person`; marking it again changes nothing.
    public func markTheoryLessonDone(_ lessonID: String, for person: Person, at date: Date) throws {
        try write {
            guard try !theoryLessonsDone(for: person).contains(lessonID) else { return }
            context.insert(TheoryLessonDone(personID: person.id, lessonID: lessonID, at: date))
        }
    }

    /// Marks `lessonID` not done for `person` again.
    public func markTheoryLessonNotDone(_ lessonID: String, for person: Person) throws {
        try write {
            for done in try lessonsDone(by: person) where done.lessonID == lessonID {
                context.delete(done)
            }
        }
    }

    /// Removes `person`'s lessons done, with the person.
    func removeTheoryLessonsDone(of person: Person) throws {
        let id = person.id
        try context.delete(model: TheoryLessonDone.self, where: #Predicate { $0.personID == id })
    }

    private func lessonsDone(by person: Person) throws -> [TheoryLessonDone] {
        let id = person.id
        return try context.fetch(
            FetchDescriptor<TheoryLessonDone>(predicate: #Predicate { $0.personID == id }))
    }
}
