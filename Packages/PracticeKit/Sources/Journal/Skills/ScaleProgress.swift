import Foundation
import SwiftData

/// How far a person has got with one scale on the scale path: the parts of
/// its gate they have passed, when they passed it all, and when they last
/// reviewed it.
///
/// It names its person by ID rather than by relationship, so adding it did
/// not change ``Person`` and the version 1 store migrates as it is; removing
/// a person removes their scale progress explicitly.
@Model
public final class ScaleProgress {
    /// The identity.
    public var id = UUID()
    /// Whose progress it is: a ``Person/id``.
    public var personID = UUID()
    /// The scale, as the scale path names it.
    public var scaleID = ""
    /// The parts of the gate passed, by name.
    public var partsPassed: [String] = []
    /// When every part was passed, if it has been.
    public var passedAt: Date?
    /// When it was last reviewed after passing: played from memory
    /// (``Journal/recordColdRun(of:clean:for:at:)``), or before that was
    /// kept, marked reviewed.
    public var reviewedAt: Date?

    /// `person`'s progress on `scaleID`, with nothing passed yet.
    public init(personID: UUID, scaleID: String) {
        self.personID = personID
        self.scaleID = scaleID
    }
}

/// When a person passed one part of a scale's gate, for the Journal's
/// block (docs/design.md, *Journal*): first, and again after a slip from
/// memory put it back. Kept beside ``ScaleProgress``, which names the
/// parts but not when.
@Model
public final class GatePartPass {
    /// The identity.
    public var id = UUID()
    /// Whose pass it is: a ``Person/id``.
    public var personID = UUID()
    /// The scale, as the scale path names it.
    public var scaleID = ""
    /// The part of its gate, by name.
    public var part = ""
    /// When it was first passed.
    public var passedAt = Date.distantPast

    /// `person`'s pass of `part` of `scaleID` at `date`.
    public init(personID: UUID, scaleID: String, part: String, at date: Date) {
        self.personID = personID
        self.scaleID = scaleID
        self.part = part
        passedAt = date
    }
}

/// One part of a scale's gate, passed: a plain value of ``GatePartPass``.
public struct PartPassed: Equatable, Sendable {
    /// The scale, as the scale path names it.
    public let scaleID: String
    /// The part, by name.
    public let part: String
    /// When it was first passed; nil when the journal kept it before it
    /// kept when.
    public let at: Date?

    /// `part` of `scaleID`, passed `at`, if known.
    public init(scaleID: String, part: String, at: Date?) {
        self.scaleID = scaleID
        self.part = part
        self.at = at
    }
}

/// Version 2 adds ``ScaleProgress``; nothing else changed.
public enum JournalSchemaV2: VersionedSchema {
    /// 2.0.0.
    public static let versionIdentifier = Schema.Version(2, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV1.models + [ScaleProgress.self]
    }
}

extension Journal {
    /// Every scale `person` has started, by scale.
    public func scaleProgress(for person: Person) throws -> [String: ScaleProgress] {
        let id = person.id
        let all = try context.fetch(
            FetchDescriptor<ScaleProgress>(predicate: #Predicate { $0.personID == id }))
        return Dictionary(all.map { ($0.scaleID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Records that `person` passed `part` of `scaleID`'s gate; when that
    /// makes `allParts` passed, the scale is passed at `date`.
    @discardableResult
    public func pass(
        _ part: String, of scaleID: String, allParts: Set<String>, for person: Person, at date: Date
    ) throws -> ScaleProgress {
        return try write {
            let progress =
                try scaleProgress(for: person)[scaleID]
                ?? {
                    let new = ScaleProgress(personID: person.id, scaleID: scaleID)
                    context.insert(new)
                    return new
                }()
            if !progress.partsPassed.contains(part) {
                progress.partsPassed.append(part)
                context.insert(
                    GatePartPass(personID: person.id, scaleID: scaleID, part: part, at: date))
            }
            if progress.passedAt == nil, allParts.isSubset(of: Set(progress.partsPassed)) {
                progress.passedAt = date
            }
            return progress
        }
    }

    /// Puts `person`'s progress on `scaleID` back to `parts` passed, and the
    /// scale not passed: undoing marking it known at `date`. With no parts,
    /// the scale is forgotten, as if never started. Only the passes
    /// marking it known added go: a part passed before, and passed again
    /// after the scale slipped, keeps when it was first passed.
    public func unpass(
        _ scaleID: String, keeping parts: [String], markedKnownAt date: Date, for person: Person
    ) throws {
        try write {
            guard let progress = try scaleProgress(for: person)[scaleID] else { return }
            if parts.isEmpty {
                context.delete(progress)
            } else {
                progress.partsPassed = parts
                progress.passedAt = nil
            }
            let id = person.id
            try context.delete(
                model: GatePartPass.self,
                where: #Predicate {
                    $0.personID == id && $0.scaleID == scaleID && !parts.contains($0.part)
                        && $0.passedAt >= date
                })
        }
    }

    /// Every gate part `person` has passed, oldest first. A part the
    /// journal kept before it kept when counts from when its scale passed,
    /// or from the distant past while the scale is unfinished.
    public func gatePartPasses(for person: Person) throws -> [PartPassed] {
        let id = person.id
        let dated = try context.fetch(
            FetchDescriptor<GatePartPass>(predicate: #Predicate { $0.personID == id })
        ).map { PartPassed(scaleID: $0.scaleID, part: $0.part, at: $0.passedAt) }
        let known = Set(dated.map { "\($0.scaleID)/\($0.part)" })
        let undated = try scaleProgress(for: person).values.flatMap { progress in
            progress.partsPassed.filter { !known.contains("\(progress.scaleID)/\($0)") }.map {
                PartPassed(scaleID: progress.scaleID, part: $0, at: progress.passedAt)
            }
        }
        // An undated part was passed before any dated one.
        return (dated + undated).sorted {
            ($0.at ?? .distantPast, $0.scaleID, $0.part) < (
                $1.at ?? .distantPast, $1.scaleID, $1.part
            )
        }
    }

    /// Removes `person`'s scale progress, with the person.
    func removeScaleProgress(of person: Person) throws {
        let id = person.id
        try context.delete(model: ScaleProgress.self, where: #Predicate { $0.personID == id })
        try context.delete(model: GatePartPass.self, where: #Predicate { $0.personID == id })
    }
}
