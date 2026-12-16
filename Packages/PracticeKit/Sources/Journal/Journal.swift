import Foundation
import SwiftData

/// The journal's schema, versioned from the start so later changes migrate
/// rather than lose a person's history.
public enum JournalSchemaV1: VersionedSchema {
    /// 1.0.0.
    public static let versionIdentifier = Schema.Version(1, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        [
            Person.self, PracticeSession.self, SessionStep.self, RepRecord.self, Goal.self,
            SongProgress.self,
            PlayTime.self,
        ]
    }
}

/// How the journal's schema moves between versions.
public enum JournalMigrationPlan: SchemaMigrationPlan {
    /// Every version, oldest first.
    public static var schemas: [any VersionedSchema.Type] {
        [
            JournalSchemaV1.self, JournalSchemaV2.self, JournalSchemaV3.self, JournalSchemaV4.self,
            JournalSchemaV5.self, JournalSchemaV6.self, JournalSchemaV7.self, JournalSchemaV8.self,
            JournalSchemaV9.self, JournalSchemaV10.self, JournalSchemaV11.self,
            JournalSchemaV12.self, JournalSchemaV13.self, JournalSchemaV14.self,
            JournalSchemaV15.self, JournalSchemaV16.self, JournalSchemaV17.self,
            JournalSchemaV18.self, JournalSchemaV19.self, JournalSchemaV20.self,
            JournalSchemaV21.self, JournalSchemaV22.self, JournalSchemaV23.self,
            JournalSchemaV24.self, JournalSchemaV25.self, JournalSchemaV26.self,
            JournalSchemaV27.self, JournalSchemaV28.self,
        ]
    }
    /// The steps between them: each version so far only adds a model.
    public static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: JournalSchemaV1.self, toVersion: JournalSchemaV2.self),
            .lightweight(fromVersion: JournalSchemaV2.self, toVersion: JournalSchemaV3.self),
            .lightweight(fromVersion: JournalSchemaV3.self, toVersion: JournalSchemaV4.self),
            .lightweight(fromVersion: JournalSchemaV4.self, toVersion: JournalSchemaV5.self),
            .lightweight(fromVersion: JournalSchemaV5.self, toVersion: JournalSchemaV6.self),
            .lightweight(fromVersion: JournalSchemaV6.self, toVersion: JournalSchemaV7.self),
            .lightweight(fromVersion: JournalSchemaV7.self, toVersion: JournalSchemaV8.self),
            .lightweight(fromVersion: JournalSchemaV8.self, toVersion: JournalSchemaV9.self),
            .lightweight(fromVersion: JournalSchemaV9.self, toVersion: JournalSchemaV10.self),
            .lightweight(fromVersion: JournalSchemaV10.self, toVersion: JournalSchemaV11.self),
            .lightweight(fromVersion: JournalSchemaV11.self, toVersion: JournalSchemaV12.self),
            .lightweight(fromVersion: JournalSchemaV12.self, toVersion: JournalSchemaV13.self),
            .lightweight(fromVersion: JournalSchemaV13.self, toVersion: JournalSchemaV14.self),
            .lightweight(fromVersion: JournalSchemaV14.self, toVersion: JournalSchemaV15.self),
            .lightweight(fromVersion: JournalSchemaV15.self, toVersion: JournalSchemaV16.self),
            .lightweight(fromVersion: JournalSchemaV16.self, toVersion: JournalSchemaV17.self),
            .lightweight(fromVersion: JournalSchemaV17.self, toVersion: JournalSchemaV18.self),
            .lightweight(fromVersion: JournalSchemaV18.self, toVersion: JournalSchemaV19.self),
            .lightweight(fromVersion: JournalSchemaV19.self, toVersion: JournalSchemaV20.self),
            .lightweight(fromVersion: JournalSchemaV20.self, toVersion: JournalSchemaV21.self),
            .lightweight(fromVersion: JournalSchemaV21.self, toVersion: JournalSchemaV22.self),
            .lightweight(fromVersion: JournalSchemaV22.self, toVersion: JournalSchemaV23.self),
            .lightweight(fromVersion: JournalSchemaV23.self, toVersion: JournalSchemaV24.self),
            .lightweight(fromVersion: JournalSchemaV24.self, toVersion: JournalSchemaV25.self),
            .lightweight(fromVersion: JournalSchemaV25.self, toVersion: JournalSchemaV26.self),
            .lightweight(fromVersion: JournalSchemaV26.self, toVersion: JournalSchemaV27.self),
            .lightweight(fromVersion: JournalSchemaV27.self, toVersion: JournalSchemaV28.self),
        ]
    }
}

/// The practice journal: who practices here and, as features land, what
/// they did. Stored with SwiftData in the library folder, beside the songs it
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

    /// The journal stored at `url`, or kept in memory when `url` is nil,
    /// given each one-time tidy it hasn't had. `beforeSaving` runs before
    /// each save; a test passes one that throws, as a full disk would make
    /// the save throw.
    public init(url: URL?, beforeSaving: @escaping @MainActor () throws -> Void = {}) throws {
        self.beforeSaving = beforeSaving
        let schema = Schema(versionedSchema: JournalSchemaV28.self)
        let configuration =
            if let url {
                ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            } else {
                ModelConfiguration(
                    schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            }
        if let url {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        container = try ModelContainer(
            for: schema, migrationPlan: JournalMigrationPlan.self, configurations: configuration)
        context = ModelContext(container)
        context.autosaveEnabled = false
        try tidyOnce(named: RebuiltScaleShapes.tidyName) { try forgetRebuiltScaleShapes() }
    }

    /// Where a library keeps its journal: a hidden folder the song scanner
    /// skips.
    public static func url(inLibrary folder: URL) -> URL {
        folder.appending(path: ".practicekit/journal.store")
    }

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
            try removeScaleProgress(of: person)
            try removeScaleColdRuns(of: person)
            try removeChangeDrills(of: person)
            try removeLessonsAndRatings(of: person)
            try removeStepTimes(of: person)
            try removeCardReviews(of: person)
            try removeTheoryLessonsDone(of: person)
            try removeReportReplies(of: person)
            try removeQuizzes(of: person)
            try removeSetlists(of: person)
            try removeOnlineLookups(of: person)
            try removeEndingsAndDetails(of: person)
            try removeGuitarOffReps(of: person)
            try removeCoveredReps(of: person)
            try removeLoopedReps(of: person)
            try removeKeyShiftedReps(of: person)
            try removeRunThroughs(of: person)
            try removeCanPlayEntries(of: person)
            let id = person.id
            try context.delete(model: GoalTarget.self, where: #Predicate { $0.personID == id })
            try context.delete(model: GoalItem.self, where: #Predicate { $0.personID == id })
            try context.delete(model: GoalDueDay.self, where: #Predicate { $0.personID == id })
            context.delete(person)
        }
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
