import Foundation
import SwiftData

/// Whether a rep was played with the song's guitar part in the mix.
public enum GuitarPart: Sendable {
    /// In the mix, as recorded: what a rep from before version 18 reads as.
    case heard
    /// Left out (muted for playing along, or in the mixer), so the person
    /// played the part themselves.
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
    /// The fastest clean cold run of the song at `songPath` that `person`
    /// played with the guitar off, ever, in BPM: the method's last check
    /// before a song is ready, once it is at full speed. Nil when there is
    /// none with a tempo.
    public func fastestCleanColdRunWithGuitarOff(
        ofSong songPath: String, for person: Person
    ) throws -> Int? {
        let id = person.id
        let marked = Set(
            try context.fetch(
                FetchDescriptor<GuitarOffRep>(predicate: #Predicate { $0.personID == id })
            ).map(\.repID))
        guard !marked.isEmpty else { return nil }
        let coldRuns = try context.fetch(
            FetchDescriptor<RepRecord>(predicate: #Predicate { $0.isColdRun && $0.isClean }))
        return coldRuns.filter { rep in
            marked.contains(rep.id) && rep.step?.session?.songPath == songPath
                && rep.step?.playsTheSessionsSong == true
        }.compactMap(\.tempoBPM).max()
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
