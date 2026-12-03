import Foundation
import SwiftData

/// One minute of changes between two chords: how many clean changes the
/// person made. Named by person ID, like ``ScaleProgress``, so ``Person``
/// stays as version 1 stored it.
@Model
public final class ChangeDrill {
    /// The identity.
    public var id = UUID()
    /// Who drilled: a ``Person/id``.
    public var personID = UUID()
    /// The song, by its folder relative to the library.
    public var songPath = ""
    /// The change, as "G→D".
    public var change = ""
    /// Clean changes in the minute.
    public var count = 0
    /// When the minute ended.
    public var at = Date.now

    /// `count` changes of `change` in `songPath` by `personID` at `date`.
    public init(personID: UUID, songPath: String, change: String, count: Int, at date: Date) {
        self.personID = personID
        self.songPath = songPath
        self.change = change
        self.count = count
        at = date
    }
}

/// A change's last and best minute.
public struct ChangeScore: Equatable, Sendable {
    /// The most recent minute's count.
    public let last: Int
    /// The best minute's count.
    public let best: Int

    /// A last minute of `last` changes and a best of `best`.
    public init(last: Int, best: Int) {
        self.last = last
        self.best = best
    }
}

/// Version 3 adds ``ChangeDrill``; nothing else changed.
public enum JournalSchemaV3: VersionedSchema {
    /// 3.0.0.
    public static let versionIdentifier = Schema.Version(3, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV2.models + [ChangeDrill.self]
    }
}

extension Journal {
    /// Records a minute of `count` changes of `change` in `songPath`.
    public func recordChanges(
        _ count: Int, of change: String, in songPath: String, for person: Person, at date: Date
    ) throws {
        context.insert(
            ChangeDrill(
                personID: person.id, songPath: songPath, change: change, count: count, at: date))
        try context.save()
    }

    /// Each drilled change's last and best minute in `songPath`, by change.
    public func changeScores(
        in songPath: String, for person: Person
    ) throws -> [String: ChangeScore] {
        let id = person.id
        let drills = try context.fetch(
            FetchDescriptor<ChangeDrill>(
                predicate: #Predicate { $0.personID == id && $0.songPath == songPath },
                sortBy: [SortDescriptor(\.at)]))
        return Dictionary(grouping: drills, by: \.change).compactMapValues { minutes in
            guard let last = minutes.last else { return nil }
            return ChangeScore(last: last.count, best: minutes.map(\.count).max() ?? last.count)
        }
    }

    /// Removes `person`'s change drills, with the person.
    func removeChangeDrills(of person: Person) throws {
        let id = person.id
        try context.delete(model: ChangeDrill.self, where: #Predicate { $0.personID == id })
    }
}
