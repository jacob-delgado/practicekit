import Foundation
import SwiftData

/// A Theory page lesson a person marked done.
@Model
public final class TheoryLessonDone {
    #Index<TheoryLessonDone>([\.person, \.lessonID])

    /// The identity.
    public var id = UUID()
    /// Who marked it done.
    public var person: Person
    /// The lesson, by its stable ID.
    public var lessonID = ""
    /// When it was marked done.
    public var doneAt = Date.now

    /// `lessonID` marked done by `person` at `date`.
    init(person: Person, lessonID: String, at date: Date) {
        self.person = person
        self.lessonID = lessonID
        doneAt = date
    }
}

extension Journal {
    /// The Theory lessons `person` has marked done, by ID.
    public func theoryLessonsDone(for person: Person) throws -> Set<String> {
        let id = person.persistentModelID
        return Set(
            try context.fetch(
                FetchDescriptor<TheoryLessonDone>(
                    predicate: #Predicate { $0.person.persistentModelID == id })
            ).map(\.lessonID))
    }

    /// Marks `lessonID` done for `person`; marking it again changes nothing.
    public func markTheoryLessonDone(_ lessonID: String, for person: Person, at date: Date) throws {
        try write {
            guard try doneMarks(of: lessonID, by: person).isEmpty else { return }
            context.insert(TheoryLessonDone(person: person, lessonID: lessonID, at: date))
        }
    }

    /// Marks `lessonID` not done for `person` again.
    public func markTheoryLessonNotDone(_ lessonID: String, for person: Person) throws {
        try write {
            for done in try doneMarks(of: lessonID, by: person) { context.delete(done) }
        }
    }

    /// `person`'s marks of `lessonID` done.
    private func doneMarks(of lessonID: String, by person: Person) throws -> [TheoryLessonDone] {
        let id = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<TheoryLessonDone>(
                predicate: #Predicate {
                    $0.person.persistentModelID == id && $0.lessonID == lessonID
                }))
    }
}
