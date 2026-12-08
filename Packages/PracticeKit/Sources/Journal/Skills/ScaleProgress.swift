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
    /// When it was last reviewed after passing.
    public var reviewedAt: Date?

    /// `person`'s progress on `scaleID`, with nothing passed yet.
    public init(personID: UUID, scaleID: String) {
        self.personID = personID
        self.scaleID = scaleID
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
        let progress =
            try scaleProgress(for: person)[scaleID]
            ?? {
                let new = ScaleProgress(personID: person.id, scaleID: scaleID)
                context.insert(new)
                return new
            }()
        if !progress.partsPassed.contains(part) { progress.partsPassed.append(part) }
        if progress.passedAt == nil, allParts.isSubset(of: Set(progress.partsPassed)) {
            progress.passedAt = date
        }
        try commit()
        return progress
    }

    /// Puts `person`'s progress on `scaleID` back to `parts` passed, and the
    /// scale not passed: undoing marking it known. With no parts, the
    /// scale is forgotten, as if never started.
    public func unpass(_ scaleID: String, keeping parts: [String], for person: Person) throws {
        guard let progress = try scaleProgress(for: person)[scaleID] else { return }
        if parts.isEmpty {
            context.delete(progress)
        } else {
            progress.partsPassed = parts
            progress.passedAt = nil
        }
        try commit()
    }

    /// Records that `person` reviewed the passed scale `scaleID` at `date`.
    public func review(_ scaleID: String, for person: Person, at date: Date) throws {
        guard let progress = try scaleProgress(for: person)[scaleID] else { return }
        progress.reviewedAt = date
        try commit()
    }

    /// Removes `person`'s scale progress, with the person.
    func removeScaleProgress(of person: Person) throws {
        let id = person.id
        try context.delete(model: ScaleProgress.self, where: #Predicate { $0.personID == id })
    }
}
