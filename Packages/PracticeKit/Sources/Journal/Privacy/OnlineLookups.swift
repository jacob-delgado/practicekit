import Foundation
import SwiftData

/// What a person lets PracticeKit look up online for their songs: missing
/// cover art from Apple's iTunes Search API, and lyrics from LRCLIB. Each is
/// off until the person says yes; a person with no record hasn't been asked.
@Model
public final class OnlineLookups {
    /// The identity.
    public var id = UUID()
    /// Whose choice it is: a ``Person/id``.
    public var personID = UUID()
    /// Whether missing cover art is looked up.
    public var coverArt = false
    /// Whether lyrics are looked up.
    public var lyrics = false
    /// When the person last chose.
    public var chosenAt = Date.now

    /// `personID`'s choice, made at `date`.
    public init(personID: UUID, coverArt: Bool, lyrics: Bool, at date: Date) {
        self.personID = personID
        self.coverArt = coverArt
        self.lyrics = lyrics
        chosenAt = date
    }
}

/// Version 12 adds ``OnlineLookups``.
public enum JournalSchemaV12: VersionedSchema {
    /// 12.0.0.
    public static let versionIdentifier = Schema.Version(12, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV11.models + [OnlineLookups.self]
    }
}

extension Journal {
    /// What `person` lets PracticeKit look up online; nil until they're asked.
    /// Their newest choice, should there ever be more than one.
    public func onlineLookups(for person: Person) throws -> OnlineLookups? {
        try choices(of: person).first
    }

    /// `person`'s choices, newest first.
    private func choices(of person: Person) throws -> [OnlineLookups] {
        let id = person.id
        return try context.fetch(
            FetchDescriptor<OnlineLookups>(
                predicate: #Predicate { $0.personID == id },
                sortBy: [SortDescriptor(\.chosenAt, order: .reverse)]))
    }

    /// Records `person`'s choice of what to look up online.
    public func setOnlineLookups(
        coverArt: Bool, lyrics: Bool, for person: Person, at date: Date
    ) throws {
        try write {
            let existing = try choices(of: person)
            if let choice = existing.first {
                choice.coverArt = coverArt
                choice.lyrics = lyrics
                choice.chosenAt = date
                // Only one choice per person stays.
                for extra in existing.dropFirst() { context.delete(extra) }
            } else {
                context.insert(
                    OnlineLookups(personID: person.id, coverArt: coverArt, lyrics: lyrics, at: date)
                )
            }
        }
    }

    /// Removes `person`'s choice, with the person.
    func removeOnlineLookups(of person: Person) throws {
        let id = person.id
        try context.delete(model: OnlineLookups.self, where: #Predicate { $0.personID == id })
    }
}
