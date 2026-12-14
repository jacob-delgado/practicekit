import Foundation
import SwiftData

/// Whether a rep was played with the song's guitar part in the mix.
public enum GuitarPart: Equatable, Sendable {
    /// In the mix, as recorded: what a rep from before version 18 reads as.
    /// A rep with the guitar left out and part of the band too (only the
    /// drums soloed) is kept as this: it isn't a run with the guitar off.
    case heard
    /// Left out (muted for playing along, or in the mixer) with drums, bass
    /// and vocals heard, so the person played the part themselves with the
    /// band.
    case silent
}

/// A rep played with the guitar turned off, so the person played its part
/// themselves: kept beside the rep. Reps from before version 18 have none,
/// and read as played with the guitar on.
@Model
public final class GuitarOffRep {
    /// The identity.
    public var id = UUID()
    /// The rep: a ``RepRecord/id``.
    public var repID = UUID()
    /// Whose rep: a ``Person/id``.
    public var personID = UUID()

    /// `repID` was played with the guitar off.
    public init(repID: UUID, personID: UUID) {
        self.repID = repID
        self.personID = personID
    }
}

/// Version 18 adds ``GuitarOffRep``.
public enum JournalSchemaV18: VersionedSchema {
    /// 18.0.0.
    public static let versionIdentifier = Schema.Version(18, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV17.models + [GuitarOffRep.self]
    }
}

extension Journal {
    /// The reps `person` played with the guitar off: their ``RepRecord/id``.
    func guitarOffRepIDs(of person: Person) throws -> Set<UUID> {
        let id = person.id
        return Set(
            try context.fetch(
                FetchDescriptor<GuitarOffRep>(predicate: #Predicate { $0.personID == id })
            ).map(\.repID))
    }

    /// Marks `rep` as played with the guitar off, by `step`'s person.
    func markGuitarOff(_ rep: RepRecord, in step: SessionStep) {
        guard let personID = step.session?.person?.id else { return }
        context.insert(GuitarOffRep(repID: rep.id, personID: personID))
    }

    /// Removes `person`'s guitar-off marks, with the person.
    func removeGuitarOffReps(of person: Person) throws {
        let id = person.id
        try context.delete(model: GuitarOffRep.self, where: #Predicate { $0.personID == id })
    }
}
