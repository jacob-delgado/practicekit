import Foundation
import SwiftData

/// When a person's song last came into Can play from outside it: what its
/// reviews count from, as a song moved back to Working On and learned
/// again starts over, while moving between Able to play and Mastered
/// keeps it. Apart from ``SongProgress/canPlaySince``, the first time,
/// which its revisits count from. A song that could be played before
/// version 25 has none.
@Model
public final class CanPlayEntry {
    /// The identity.
    public var id = UUID()
    /// Whose song: a ``Person/id``.
    public var personID = UUID()
    /// The song, by its folder relative to the library.
    public var songPath = ""
    /// When it came into Can play.
    public var enteredAt = Date.distantPast

    /// `personID`'s song `songPath`, come into Can play at `date`.
    public init(personID: UUID, songPath: String, at date: Date) {
        self.personID = personID
        self.songPath = songPath
        enteredAt = date
    }
}

/// Version 25 adds ``CanPlayEntry``.
public enum JournalSchemaV25: VersionedSchema {
    /// 25.0.0.
    public static let versionIdentifier = Schema.Version(25, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV24.models + [CanPlayEntry.self]
    }
}

extension Journal {
    /// When each song `person` can play came into Can play, by song path:
    /// what its reviews count from. A song there since before that was
    /// kept counts from its last change of status, as it did then.
    public func canPlayDates(for person: Person) throws -> [String: Date] {
        let personID = person.id
        let entered = Dictionary(
            try context.fetch(FetchDescriptor<CanPlayEntry>()).filter { $0.personID == personID }
                .map { ($0.songPath, $0.enteredAt) },
            uniquingKeysWith: { first, _ in first })
        let playable = try context.fetch(FetchDescriptor<SongProgress>()).filter {
            $0.person?.id == personID && $0.status.canPlay
        }
        return Dictionary(
            playable.map { ($0.songPath, entered[$0.songPath] ?? $0.changedAt) },
            uniquingKeysWith: { first, _ in first })
    }

    /// Notes that `songPath` came into Can play for `personID` at `date`.
    func noteCanPlay(_ songPath: String, for personID: UUID, at date: Date) throws {
        let existing = try context.fetch(
            FetchDescriptor<CanPlayEntry>(predicate: #Predicate { $0.songPath == songPath })
        )
        .first { $0.personID == personID }
        if let existing {
            existing.enteredAt = date
        } else {
            context.insert(CanPlayEntry(personID: personID, songPath: songPath, at: date))
        }
    }

    /// Removes when `person`'s songs came into Can play.
    func removeCanPlayEntries(of person: Person) throws {
        let id = person.id
        try context.delete(model: CanPlayEntry.self, where: #Predicate { $0.personID == id })
    }
}
