import Foundation
import SwiftData

/// How a review's run through its song ended, when it wasn't clean:
/// whether the person kept going to the end or stopped, and the part
/// where it slipped. Kept beside the run, the review step's first rep; a
/// run from before version 24 has none.
@Model
public final class RunThroughEnding {
    /// The identity.
    public var id = UUID()
    /// The run: a ``RepRecord/id``.
    public var repID = UUID()
    /// Whose run: a ``Person/id``.
    public var personID = UUID()
    /// Whether it stopped before the end, rather than kept going.
    public var stopped = false
    /// The identity of the part where it slipped, when the person said.
    public var partID: String?
    /// That part's name as it was then: "Bridge".
    public var partName: String?

    /// `repID` of `personID` stopped or kept going, slipping in the part
    /// `partID` named `partName`.
    public init(repID: UUID, personID: UUID, stopped: Bool, partID: String?, partName: String?) {
        self.repID = repID
        self.personID = personID
        self.stopped = stopped
        self.partID = partID
        self.partName = partName
    }
}

/// Version 24 adds ``RunThroughEnding``.
public enum JournalSchemaV24: VersionedSchema {
    /// 24.0.0.
    public static let versionIdentifier = Schema.Version(24, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV23.models + [RunThroughEnding.self]
    }
}

/// A review's run through its song: its first run, as it went.
public struct ReviewRun: Equatable, Sendable {
    /// How it went.
    public enum Ending: String, Codable, Equatable, Sendable {
        /// Clean, start to finish.
        case clean
        /// Not clean, but the person kept going to the end: what a miss
        /// from before version 24 reads as, as nothing said it stopped.
        case keptGoing
        /// The person stopped, or lost their place and sat out.
        case stopped
    }

    /// A part of the song, where a run slipped.
    public struct Part: Equatable, Sendable {
        /// The part's identity, its section's.
        public let id: String
        /// Its name: "Bridge".
        public let name: String

        /// The part `name`, of identity `id`.
        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// What the review played, as the step keeps it: "song:Harbor Road".
    public let item: String
    /// When it was played.
    public let playedAt: Date
    /// How it went.
    public let ending: Ending
    /// The part where it slipped, when the person said.
    public let slippedIn: Part?

    /// The run of `item` at `playedAt`, ending `ending`, slipped in
    /// `slippedIn`.
    public init(item: String, playedAt: Date, ending: Ending, slippedIn: Part?) {
        self.item = item
        self.playedAt = playedAt
        self.ending = ending
        self.slippedIn = slippedIn
    }
}

extension Journal {
    /// Keeps how the run through `step`'s song ended, its first rep,
    /// when it wasn't clean: kept going or `stopped`, slipped in `part`.
    public func recordRunThrough(
        _ ending: ReviewRun.Ending, slippedIn part: ReviewRun.Part?, in step: SessionStep
    ) throws {
        guard ending != .clean, let run = step.orderedReps.first,
            let personID = step.session?.person?.id
        else { return }
        context.insert(
            RunThroughEnding(
                repID: run.id, personID: personID, stopped: ending == .stopped,
                partID: part?.id, partName: part?.name))
        try commit()
    }

    /// `step`'s run through, its first rep, as its tally says it; nil for
    /// any step but a review, and a review not played yet.
    func runThrough(of step: SessionStep) throws -> StepTally.RunThrough? {
        guard let run = step.runThroughRep else { return nil }
        let runID = run.id
        let ending = try context.fetch(
            FetchDescriptor<RunThroughEnding>(predicate: #Predicate { $0.repID == runID })
        ).first
        let guitarOff = try context.fetchCount(
            FetchDescriptor<GuitarOffRep>(predicate: #Predicate { $0.repID == runID }))
        return StepTally.RunThrough(
            ending: Self.ending(of: run, ending), tempoBPM: run.tempoBPM,
            isGuitarOff: guitarOff > 0, slippedIn: ending?.partName)
    }

    /// `person`'s review runs, oldest first: each review step's first rep,
    /// with what the step reviewed and how the run ended.
    public func reviewRuns(for person: Person) throws -> [ReviewRun] {
        let personID = person.id
        let kind = SessionStep.reviewKind
        let steps = try context.fetch(
            FetchDescriptor<SessionStep>(predicate: #Predicate { $0.kind == kind })
        ).filter { $0.session?.person?.id == personID }
        let endings = Dictionary(
            try context.fetch(
                FetchDescriptor<RunThroughEnding>(predicate: #Predicate { $0.personID == personID })
            ).map { ($0.repID, $0) }, uniquingKeysWith: { first, _ in first })
        return try steps.compactMap { step in
            guard let session = step.session, let run = step.orderedReps.first,
                let item = try details(of: session)[step.order]?.item
            else { return nil }
            return ReviewRun(
                item: item, playedAt: run.playedAt,
                ending: Self.ending(of: run, endings[run.id]),
                slippedIn: Self.part(of: endings[run.id]))
        }.sorted { $0.playedAt < $1.playedAt }
    }

    /// How `run` went, by its mark and the `ending` kept beside it.
    private static func ending(of run: RepRecord, _ ending: RunThroughEnding?) -> ReviewRun.Ending {
        if run.isClean { return .clean }
        return ending?.stopped == true ? .stopped : .keptGoing
    }

    /// The part `ending` says the run slipped in, if it says.
    private static func part(of ending: RunThroughEnding?) -> ReviewRun.Part? {
        guard let id = ending?.partID else { return nil }
        return ReviewRun.Part(id: id, name: ending?.partName ?? "")
    }

    /// Removes `person`'s run-through endings, with the person.
    func removeRunThroughEndings(of person: Person) throws {
        let id = person.id
        try context.delete(model: RunThroughEnding.self, where: #Predicate { $0.personID == id })
    }
}

extension SessionStep {
    /// The kind a review step is kept as.
    static let reviewKind = "review"

    /// A review step's first rep, its run through, said apart from the
    /// reps after it; nil for any other step, or one not played yet.
    var runThroughRep: RepRecord? {
        kind == Self.reviewKind ? orderedReps.first : nil
    }
}
