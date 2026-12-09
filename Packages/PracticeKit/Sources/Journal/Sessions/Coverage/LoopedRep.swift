import Foundation
import SwiftData

/// The loop a rep was played over, in seconds of its song.
public struct RepLoop: Equatable, Sendable {
    /// Where the loop starts and ends.
    public let seconds: ClosedRange<Double>
    /// Seconds an edge can move, less than which a loop is the same: a
    /// bar of the song when played, so a loop nudged by a beat is, and one
    /// moved a bar along isn't.
    public let leeway: Double

    /// The loop over `seconds`, the same within `leeway`.
    public init(seconds: ClosedRange<Double>, leeway: Double) {
        self.seconds = seconds
        self.leeway = leeway
    }

    /// Whether `other` is the same passage: each edge moved less than
    /// this loop's leeway.
    func isSame(as other: ClosedRange<Double>) -> Bool {
        abs(seconds.lowerBound - other.lowerBound) < leeway
            && abs(seconds.upperBound - other.upperBound) < leeway
    }
}

/// The loop a rep over a section or a plain loop was played over, kept
/// beside it: a section's edges can move later, and a plain loop has no
/// other record of where it was. A rep from before version 21 has none.
@Model
public final class LoopedRep {
    /// The identity.
    public var id = UUID()
    /// The rep: a ``RepRecord/id``.
    public var repID = UUID()
    /// Whose rep: a ``Person/id``.
    public var personID = UUID()
    /// Where the loop started, in seconds of the song.
    public var startSeconds = 0.0
    /// Where it ended.
    public var endSeconds = 0.0
    /// Seconds an edge could move and still be the same loop.
    public var leewaySeconds = 0.0

    /// `repID` of `personID` was played over `loop`.
    public init(repID: UUID, personID: UUID, loop: RepLoop) {
        self.repID = repID
        self.personID = personID
        startSeconds = loop.seconds.lowerBound
        endSeconds = max(loop.seconds.upperBound, loop.seconds.lowerBound)
        leewaySeconds = loop.leeway
    }

    /// The loop.
    var loop: RepLoop {
        RepLoop(seconds: startSeconds...max(endSeconds, startSeconds), leeway: leewaySeconds)
    }
}

/// Version 21: the loop each rep over one was played over.
public enum JournalSchemaV21: VersionedSchema {
    /// 21.0.0.
    public static let versionIdentifier = Schema.Version(21, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV20.models + [LoopedRep.self]
    }
}

extension Journal {
    /// Keeps the loop `rep` was played over, when it covered a section or
    /// a plain loop.
    func markLoop(_ loop: RepLoop?, of rep: RepRecord, covering: RepCoverage, in step: SessionStep)
    {
        guard let loop, covering != .wholeSong, let personID = step.session?.person?.id else {
            return
        }
        context.insert(LoopedRep(repID: rep.id, personID: personID, loop: loop))
    }

    /// The loops `reps` were played over, by rep.
    func loops(of reps: [UUID]) throws -> [UUID: RepLoop] {
        let marks = try context.fetch(
            FetchDescriptor<LoopedRep>(predicate: #Predicate { reps.contains($0.repID) }))
        return Dictionary(
            marks.map { ($0.repID, $0.loop) }, uniquingKeysWith: { first, _ in first })
    }

    /// Removes the loops `person`'s reps were played over, with the
    /// person.
    func removeLoopedReps(of person: Person) throws {
        let id = person.id
        try context.delete(model: LoopedRep.self, where: #Predicate { $0.personID == id })
    }
}
