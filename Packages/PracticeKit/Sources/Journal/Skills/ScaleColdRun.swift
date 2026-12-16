import Foundation
import SwiftData

/// One run of a passed scale from memory, judged clean or missed: a check
/// in the days after it passed, or the first run of its weekly review
/// (docs/design.md, *Guided step views*). Kept beside ``ScaleProgress``
/// and named by person ID like it. Not a session's rep: the scale step's
/// reps count toward the scale it works on, which may be another.
@Model
public final class ScaleColdRun {
    /// The identity.
    public var id = UUID()
    /// Whose run it is: a ``Person/id``.
    public var personID = UUID()
    /// The scale, as the scale path names it.
    public var scaleID = ""
    /// When it was played.
    public var playedAt = Date.distantPast
    /// Whether it was clean.
    public var isClean = false
    /// The part of its gate a miss that slipped put back to pass again;
    /// nil for any other run.
    public var relearnedPart: String?

    /// `person`'s run of `scaleID` from memory at `date`, clean or not;
    /// a slip puts `relearnedPart` back to pass again.
    public init(
        personID: UUID, scaleID: String, at date: Date, clean: Bool, relearnedPart: String? = nil
    ) {
        self.personID = personID
        self.scaleID = scaleID
        playedAt = date
        isClean = clean
        self.relearnedPart = relearnedPart
    }
}

/// A run of a passed scale from memory: a plain value of ``ScaleColdRun``.
public struct ColdRunPlayed: Equatable, Sendable {
    /// The scale, as the scale path names it.
    public let scaleID: String
    /// When it was played.
    public let at: Date
    /// Whether it was clean.
    public let isClean: Bool
    /// The part a miss that slipped put back to pass again; nil for any
    /// other run.
    public let relearnedPart: String?

    /// A run of `scaleID` played `at`, clean or not, a slip putting
    /// `relearnedPart` back.
    public init(scaleID: String, at: Date, isClean: Bool, relearnedPart: String? = nil) {
        self.scaleID = scaleID
        self.at = at
        self.isClean = isClean
        self.relearnedPart = relearnedPart
    }
}

/// Version 20 adds ``ScaleColdRun``.
public enum JournalSchemaV20: VersionedSchema {
    /// 20.0.0.
    public static let versionIdentifier = Schema.Version(20, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV19.models + [ScaleColdRun.self]
    }
}

extension Journal {
    /// Records that `person` played the passed scale `scaleID` once from
    /// memory at `date`, clean or not: it was reviewed then.
    public func recordColdRun(
        of scaleID: String, clean: Bool, for person: Person, at date: Date
    ) throws {
        try write {
            context.insert(
                ScaleColdRun(personID: person.id, scaleID: scaleID, at: date, clean: clean))
            if let progress = try scaleProgress(for: person)[scaleID] { progress.reviewedAt = date }
        }
    }

    /// Records that `person` missed the passed scale `scaleID` from memory
    /// at `date` once too often: it is passed no longer, with `part` of
    /// its gate to pass again, in one save. When each part first passed
    /// stays, so the Journal's past weeks don't change.
    public func recordSlip(
        of scaleID: String, relearning part: String, for person: Person, at date: Date
    ) throws {
        try write {
            context.insert(
                ScaleColdRun(
                    personID: person.id, scaleID: scaleID, at: date, clean: false,
                    relearnedPart: part))
            if let progress = try scaleProgress(for: person)[scaleID] {
                progress.partsPassed.removeAll { $0 == part }
                progress.passedAt = nil
                progress.reviewedAt = nil
            }
        }
    }

    /// Every run from memory `person` has played, by scale, oldest first.
    public func scaleColdRuns(for person: Person) throws -> [String: [ColdRunPlayed]] {
        let id = person.id
        let runs = try context.fetch(
            FetchDescriptor<ScaleColdRun>(
                predicate: #Predicate { $0.personID == id }, sortBy: [SortDescriptor(\.playedAt)]))
        return Dictionary(
            grouping: runs.map {
                ColdRunPlayed(
                    scaleID: $0.scaleID, at: $0.playedAt, isClean: $0.isClean,
                    relearnedPart: $0.relearnedPart)
            },
            by: \.scaleID)
    }

    /// Removes `person`'s runs from memory, with the person.
    func removeScaleColdRuns(of person: Person) throws {
        let id = person.id
        try context.delete(model: ScaleColdRun.self, where: #Predicate { $0.personID == id })
    }
}
