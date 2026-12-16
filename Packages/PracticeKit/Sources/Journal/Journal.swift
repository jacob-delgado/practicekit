import Foundation
import SwiftData

/// The practice journal: who practices here and what they did. Stored with
/// SwiftData in a folder of its own (``Storage``), apart from the songs it
/// talks about.
@MainActor
public final class Journal {
    /// Why the journal could not be used.
    public enum Failure: Error, Equatable {
        /// The last person cannot be removed: someone has to be practicing.
        case lastPerson
        /// The store refused the change as invalid. Nothing of it was kept,
        /// and the journal carries on.
        case notSaved
        /// A save failed, as on a full disk, and the journal closed: it
        /// writes nothing more, and only a journal opened afresh does.
        case closed
        /// A run from memory of a scale the person never started.
        case scaleNotStarted
    }

    /// The container, for tests that count what the store holds.
    public let container: ModelContainer
    /// The one context every write and read goes through: never the
    /// container's main context, and saved only by ``write(_:)``.
    let context: ModelContext
    private let beforeSaving: @MainActor () throws -> Void
    private var isClosed = false
    private var isWriting = false

    /// Called once the journal has closed, on the main actor's next turn,
    /// after the write that failed is over. Set by whoever holds the
    /// journal, to open it afresh.
    public var onClose: (@MainActor () -> Void)?

    /// The journal kept as `storage` says, as it stands `now`: its record
    /// of changes made over a week before is let go. `beforeSaving` runs
    /// before each save; a test passes one that throws, as a full disk
    /// would make the save throw, and the journal closes.
    public convenience init(
        storage: Storage, beforeSaving: @escaping @MainActor () throws -> Void = {},
        now: Date = .now
    ) throws(OpenFailure) {
        self.init(container: try Self.container(for: storage, at: now), beforeSaving: beforeSaving)
        if case .folder = storage { trimHistory(before: now - Self.historyKept) }
    }

    /// The journal in `container`.
    init(container: ModelContainer, beforeSaving: @escaping @MainActor () throws -> Void) {
        self.beforeSaving = beforeSaving
        self.container = container
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    /// How long SwiftData's record of changes is kept.
    private static let historyKept: TimeInterval = 7 * 86_400

    /// Everyone, in the order they were added.
    public func people() throws -> [Person] {
        try context.fetch(FetchDescriptor<Person>(sortBy: [SortDescriptor(\.createdAt)]))
    }

    /// Adds a person, giving them the next avatar color.
    @discardableResult
    public func addPerson(named name: String, role: Person.Role) throws -> Person {
        return try write {
            let count = try context.fetchCount(FetchDescriptor<Person>())
            let person = Person(
                name: name, role: role, color: Person.colors[count % Person.colors.count])
            context.insert(person)
            return person
        }
    }

    /// The people, adding one called `name` first if there is nobody yet.
    public func peopleAddingFirst(named name: String) throws -> [Person] {
        let everyone = try people()
        guard everyone.isEmpty else { return everyone }
        return [try addPerson(named: name, role: .student)]
    }

    /// Removes a person and everything that is theirs. The last person stays.
    public func remove(_ person: Person) throws {
        try write {
            guard try context.fetchCount(FetchDescriptor<Person>()) > 1 else {
                throw Failure.lastPerson
            }
            try removeOneWayRows(of: person)
            context.delete(person)
        }
    }

    /// Deletes the rows that link to `person` one way, each kind in one
    /// statement that takes each row's own children with it: none links
    /// back, so the person's own delete reaches none of them.
    private func removeOneWayRows(of person: Person) throws {
        let personID = person.persistentModelID
        try context.delete(
            model: SongProgress.self, where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: PlayTime.self, where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: ChangeDrill.self, where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: Setlist.self, where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: PracticeSession.self,
            where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: Goal.self, where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: CardReview.self, where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: QuizDay.self, where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: ScaleProgress.self,
            where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: LessonDay.self, where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: TheoryLessonDone.self,
            where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: ReportComment.self, where: #Predicate { $0.person.persistentModelID == personID }
        )
        try context.delete(
            model: ReportSuggestion.self,
            where: #Predicate { $0.person.persistentModelID == personID })
        try context.delete(
            model: TakenBackReplyItem.self,
            where: #Predicate { $0.person.persistentModelID == personID })
    }

    /// Changes `person`'s name and role.
    public func update(_ person: Person, name: String, role: Person.Role) throws {
        try write {
            person.name = name
            person.role = role
        }
    }

    /// Does `work` and saves what it changed, all of it or none. A throw
    /// from `work` undoes its changes and is rethrown; a save the store
    /// refuses as invalid is undone and throws ``Failure/notSaved``. Any
    /// other failed save closes the journal (``Failure/closed``): a context
    /// whose save failed on a full disk saves what it undid once there is
    /// room again, so it is never saved again. A write never calls another.
    func write<Result>(_ work: () throws -> Result) throws -> Result {
        guard !isClosed else { throw Failure.closed }
        assert(!isWriting, "A journal write called another")
        isWriting = true
        defer { isWriting = false }
        let result: Result
        do {
            result = try work()
        } catch {
            context.rollback()
            throw error
        }
        try save()
        return result
    }

    private func save() throws {
        guard context.hasChanges else { return }
        do {
            try beforeSaving()
            try context.save()
        } catch {
            context.rollback()
            if Self.isRefusedAsInvalid(error) { throw Failure.notSaved }
            close()
            throw Failure.closed
        }
    }

    /// Whether the store refused a save as invalid, one of Core Data's
    /// validation errors (1550–1679), after which the context saves only
    /// what changes next. Read as the error's domain and code alone.
    private static func isRefusedAsInvalid(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain && (1_550...1_679).contains(error.code)
    }

    private func close() {
        isClosed = true
        // A task of its own, so whoever holds the journal hears it closed
        // once the write that failed, and its caller, are over.
        Task { [onClose] in onClose?() }
    }

    /// The people whose journals `viewer` may read: a teacher reads every
    /// student's; a student reads only their own.
    public func readableJournals(for viewer: Person) throws -> [Person] {
        guard viewer.role == .teacher else { return [viewer] }
        return try people().filter { $0.role == .student || $0.id == viewer.id }
    }
}
