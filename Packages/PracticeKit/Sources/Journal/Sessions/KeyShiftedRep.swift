import Foundation
import SwiftData

/// A rep played with the song moved from the key it was recorded in, kept
/// beside it: a run a half step up isn't the song in the band's key. A rep
/// from before version 22 has none, and reads as played as recorded.
@Model
public final class KeyShiftedRep {
    /// The identity.
    public var id = UUID()
    /// The rep: a ``RepRecord/id``.
    public var repID = UUID()
    /// Whose rep: a ``Person/id``.
    public var personID = UUID()
    /// How far Key moved the song, in semitones, up when positive.
    public var semitones = 0

    /// `repID` of `personID` was played with the song moved `semitones`.
    public init(repID: UUID, personID: UUID, semitones: Int) {
        self.repID = repID
        self.personID = personID
        self.semitones = semitones
    }
}

/// Version 22 adds ``KeyShiftedRep``.
public enum JournalSchemaV22: VersionedSchema {
    /// 22.0.0.
    public static let versionIdentifier = Schema.Version(22, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV21.models + [KeyShiftedRep.self]
    }
}

extension Journal {
    /// How far Key moved the song for each of `step`'s reps that weren't
    /// played as recorded, in semitones, by ``RepRecord/id``.
    public func keyShifts(ofRepsIn step: SessionStep) throws -> [UUID: Int] {
        let reps = step.orderedReps.map(\.id)
        let marks = try context.fetch(
            FetchDescriptor<KeyShiftedRep>(predicate: #Predicate { reps.contains($0.repID) }))
        return Dictionary(
            marks.map { ($0.repID, $0.semitones) }, uniquingKeysWith: { first, _ in first })
    }

    /// The reps of `person`'s that Key moved from the song's key, by
    /// ``RepRecord/id``.
    func keyShiftedRepIDs(of person: Person) throws -> Set<UUID> {
        let id = person.id
        return Set(
            try context.fetch(
                FetchDescriptor<KeyShiftedRep>(predicate: #Predicate { $0.personID == id })
            ).map(\.repID))
    }

    /// Keeps how far Key moved the song for `rep`, by `step`'s person,
    /// unless it was played as recorded.
    func markKeyShift(_ semitones: Int, of rep: RepRecord, in step: SessionStep) {
        guard semitones != 0, let personID = step.session?.person?.id else { return }
        context.insert(KeyShiftedRep(repID: rep.id, personID: personID, semitones: semitones))
    }

    /// Removes how far Key moved `person`'s reps, with the person.
    func removeKeyShiftedReps(of person: Person) throws {
        let id = person.id
        try context.delete(model: KeyShiftedRep.self, where: #Predicate { $0.personID == id })
    }
}
