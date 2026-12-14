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
    }

    /// The container, for views that query it directly.
    public let container: ModelContainer
    var context: ModelContext { container.mainContext }
    private let saving: @MainActor (ModelContext) throws -> Void

    /// The journal stored at `url`, or kept in memory when `url` is nil,
    /// given each one-time tidy it hasn't had. `saving` writes the
    /// context's changes to the store; a test passes one that fails, as a
    /// full disk would.
    public init(
        url: URL?, saving: @escaping @MainActor (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        self.saving = saving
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
        try tidyOnce(named: RebuiltScaleShapes.tidyName) { try forgetRebuiltScaleShapes() }
        try tidyOnce(named: Self.songsPlacedOnceTidy) { try placeEachSongOnce() }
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
        let count = try context.fetchCount(FetchDescriptor<Person>())
        let person = Person(
            name: name, role: role, color: Person.colors[count % Person.colors.count])
        context.insert(person)
        try commit()
        return person
    }

    /// The people, adding one called `name` first if there is nobody yet.
    public func peopleAddingFirst(named name: String) throws -> [Person] {
        let everyone = try people()
        guard everyone.isEmpty else { return everyone }
        return [try addPerson(named: name, role: .student)]
    }

    /// Removes a person and everything that is theirs. The last person stays.
    public func remove(_ person: Person) throws {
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
        try commit()
    }

    /// Saves changes made to people directly (a rename).
    public func save() throws {
        try commit()
    }

    /// Writes the context's changes to the store. If that fails they are
    /// undone, so the journal shows only what is saved and a write tried
    /// again is made once, not twice when the disk recovers.
    func commit() throws {
        do {
            try saving(context)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Does `work`, all of it or none: a throw part way undoes what it
    /// changed, which the next save would keep otherwise.
    func atomically<Result>(_ work: () throws -> Result) throws -> Result {
        do {
            return try work()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// The people whose journals `viewer` may read: a teacher reads every
    /// student's; a student reads only their own.
    public func readableJournals(for viewer: Person) throws -> [Person] {
        guard viewer.role == .teacher else { return [viewer] }
        return try people().filter { $0.role == .student || $0.id == viewer.id }
    }
}
