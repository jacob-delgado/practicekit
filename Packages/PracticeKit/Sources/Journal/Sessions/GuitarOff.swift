import Foundation
import SwiftData

/// Whether a rep was played with the song's guitar part in the mix.
public enum GuitarPart: Equatable, Sendable {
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
    /// The fastest clean cold run of the whole song at `songPath` that
    /// `person` played with the guitar off in a finished session, ever, in
    /// BPM: the method's last check before a song is ready, once it is at
    /// full speed. A part's cold run is not the song's. Nil when there is
    /// none with a tempo.
    public func fastestCleanColdRunWithGuitarOff(
        ofSong songPath: String, for person: Person
    ) throws -> Int? {
        let id = person.id
        let marked = try context.fetch(
            FetchDescriptor<GuitarOffRep>(predicate: #Predicate { $0.personID == id })
        ).map(\.repID)
        guard !marked.isEmpty else { return nil }
        let coldRuns = try context.fetch(
            FetchDescriptor<RepRecord>(
                predicate: #Predicate { marked.contains($0.id) && $0.isColdRun && $0.isClean }))
        let parts = try partSteps(of: person)
        return coldRuns.filter { rep in
            guard let step = rep.step, let session = step.session else { return false }
            return session.songPath == songPath && session.endedAt != nil
                && step.playsTheSessionsSong && !parts.contains(PartStep(step))
        }.compactMap(\.tempoBPM).max()
    }

    /// The reps `person` played with the guitar off: their ``RepRecord/id``.
    func guitarOffRepIDs(of person: Person) throws -> Set<UUID> {
        let id = person.id
        return Set(
            try context.fetch(
                FetchDescriptor<GuitarOffRep>(predicate: #Predicate { $0.personID == id })
            ).map(\.repID))
    }

    /// The steps of `person`'s sessions that worked on one part of a song,
    /// not the whole: their detail names the part.
    func partSteps(of person: Person) throws -> Set<PartStep> {
        let id = person.id
        let details = try context.fetch(
            FetchDescriptor<StepDetail>(
                predicate: #Predicate { $0.personID == id && $0.item != nil }))
        return Set(details.map { PartStep(sessionID: $0.sessionID, order: $0.order) })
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

/// A step by its session and place, to match a step against its detail.
struct PartStep: Hashable {
    let sessionID: UUID
    let order: Int

    init(sessionID: UUID, order: Int) {
        self.sessionID = sessionID
        self.order = order
    }

    /// `step`'s place, or a place no detail has when it has no session.
    init(_ step: SessionStep) {
        self.init(sessionID: step.session?.id ?? UUID(), order: step.order)
    }
}
