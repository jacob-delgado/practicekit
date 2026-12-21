import Foundation
import SwiftData

/// How far a person has got with one scale on the scale path: when they
/// passed each part of its gate, when they passed it all, and its runs
/// from memory since. Its passes and runs are its own, removed with it.
@Model
public final class ScaleProgress {
    #Index<ScaleProgress>([\.person, \.scaleID])

    /// The identity.
    public internal(set) var id = UUID()
    /// Whose progress it is.
    public internal(set) var person: Person
    /// The scale, as the scale path names it.
    public internal(set) var scaleID = ""
    /// When every part was passed, as the gate then asked; nil while it
    /// is not. The journal doesn't know which parts a gate asks for.
    public internal(set) var passedAt: Date?
    /// Each pass of a part of its gate.
    @Relationship(deleteRule: .cascade, inverse: \GatePartPass.progress)
    var passes: [GatePartPass]? = []
    /// Each run of it from memory.
    @Relationship(deleteRule: .cascade, inverse: \ScaleColdRun.progress)
    var coldRuns: [ScaleColdRun]? = []

    /// `person`'s progress on `scaleID`, with nothing passed yet.
    init(person: Person, scaleID: String) {
        self.person = person
        self.scaleID = scaleID
    }

    /// The parts of the gate passed, by name: each whose latest pass
    /// comes after the latest slip that put it back.
    public var partsPassed: Set<String> {
        Self.partsPassed(passes: passes ?? [], slips: coldRuns ?? [])
    }

    /// The parts of `passes` passed, by name, against the runs among
    /// `slips` that slipped: each whose latest pass comes after the latest
    /// slip that put it back.
    static func partsPassed(passes: [GatePartPass], slips: [ScaleColdRun]) -> Set<String> {
        let slipped = Dictionary(
            slips.compactMap { run in run.relearnedPart.map { ($0, run.playedAt) } },
            uniquingKeysWith: max)
        let passed = Dictionary(passes.map { ($0.part, $0.passedAt) }, uniquingKeysWith: max)
        return Set(passed.filter { part, at in slipped[part].map { at > $0 } ?? true }.keys)
    }

    /// When it was last reviewed: its latest run from memory since it
    /// passed; nil while it is not passed, or not run since.
    public var reviewedAt: Date? {
        guard let passedAt else { return nil }
        return (coldRuns ?? []).map(\.playedAt).filter { $0 >= passedAt }.max()
    }
}

/// When a person passed one part of a scale's gate, for the Journal's
/// block (docs/design.md, *Journal*): first, and again after a slip from
/// memory put it back.
@Model
final class GatePartPass {
    /// The identity.
    var id = UUID()
    /// The progress it is part of.
    var progress: ScaleProgress
    /// The part of its gate, by name.
    var part = ""
    /// When it was passed.
    var passedAt = Date.distantPast

    /// A pass of `part` in `progress` at `date`.
    init(_ part: String, in progress: ScaleProgress, at date: Date) {
        self.progress = progress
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
    /// When it was passed.
    public let at: Date

    /// `part` of `scaleID`, passed `at`.
    public init(scaleID: String, part: String, at: Date) {
        self.scaleID = scaleID
        self.part = part
        self.at = at
    }
}

extension Journal {
    /// Every scale `person` has started, by scale.
    public func scaleProgress(for person: Person) throws -> [String: ScaleProgress] {
        let id = person.persistentModelID
        var descriptor = FetchDescriptor<ScaleProgress>(
            predicate: #Predicate { $0.person.persistentModelID == id })
        descriptor.relationshipKeyPathsForPrefetching = [\.passes, \.coldRuns]
        let all = try context.fetch(descriptor)
        return Dictionary(all.map { ($0.scaleID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// `person`'s progress on `scaleID`, if they started it.
    func progress(on scaleID: String, for person: Person) throws -> ScaleProgress? {
        let id = person.persistentModelID
        var descriptor = FetchDescriptor<ScaleProgress>(
            predicate: #Predicate { $0.person.persistentModelID == id && $0.scaleID == scaleID })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Records that `person` passed `part` of `scaleID`'s gate; when that
    /// makes `allParts` passed, the scale is passed at `date`.
    @discardableResult
    public func pass(
        _ part: String, of scaleID: String, allParts: Set<String>, for person: Person, at date: Date
    ) throws -> ScaleProgress {
        try write {
            let progress =
                try self.progress(on: scaleID, for: person)
                ?? {
                    let new = ScaleProgress(person: person, scaleID: scaleID)
                    context.insert(new)
                    return new
                }()
            if !progress.partsPassed.contains(part) {
                context.insert(GatePartPass(part, in: progress, at: date))
            }
            if progress.passedAt == nil, allParts.isSubset(of: progress.partsPassed) {
                progress.passedAt = date
            }
            return progress
        }
    }

    /// Puts `person`'s progress on `scaleID` back to `parts` passed, and the
    /// scale not passed: undoing marking it known at `date`. Only the
    /// passes marking it known added go: a part passed before, and passed
    /// again after the scale slipped, keeps when it was first passed. A
    /// scale left with no pass and no run from memory is forgotten, as if
    /// never started.
    public func unpass(
        _ scaleID: String, keeping parts: [String], markedKnownAt date: Date, for person: Person
    ) throws {
        try write {
            guard let progress = try progress(on: scaleID, for: person) else { return }
            let passes = progress.passes ?? []
            let added = passes.filter { !parts.contains($0.part) && $0.passedAt >= date }
            if added.count == passes.count, (progress.coldRuns ?? []).isEmpty {
                context.delete(progress)
                return
            }
            progress.passedAt = nil
            for pass in added { context.delete(pass) }
        }
    }

    /// Every pass of a gate part `person` has made, oldest first.
    public func gatePartPasses(for person: Person) throws -> [PartPassed] {
        let id = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<GatePartPass>(
                predicate: #Predicate { $0.progress.person.persistentModelID == id })
        ).map { PartPassed(scaleID: $0.progress.scaleID, part: $0.part, at: $0.passedAt) }
            .sorted { ($0.at, $0.scaleID, $0.part) < ($1.at, $1.scaleID, $1.part) }
    }
}
