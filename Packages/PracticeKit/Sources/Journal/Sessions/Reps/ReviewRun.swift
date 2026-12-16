import Foundation
import SwiftData

/// A review's run through its song, its first rep, as kept: what it
/// played (a review or a play-through, of the song or one part of it),
/// at what full speed, and how it went. Kept as soon as it is rated, and
/// again as a miss says whether it kept going and where it slipped; a
/// review from before version 24 has none, and its first rep is a rep.
@Model
public final class KeptRunThrough {
    /// The identity.
    public var id = UUID()
    /// The run: a ``RepRecord/id``.
    public var repID = UUID()
    /// Whose run: a ``Person/id``.
    public var personID = UUID()
    /// What the review played, as its step keeps it: "song:Harbor Road".
    public var item = ""
    /// When it was played.
    public var playedAt = Date.distantPast
    /// What it was: "review" or "playThrough".
    public var kind = "review"
    /// The identity of the one part it played; nil for the whole song.
    public var partID: String?
    /// That part's name as it was then: "Verse".
    public var partName: String?
    /// The song's full speed then, when known.
    public var fullSpeedBPM: Int?
    /// How it went: "clean", "missed" (not yet said how), "keptGoing"
    /// or "stopped".
    public var ending = "missed"
    /// The identity of the part where it slipped, when the person said.
    public var slippedPartID: String?
    /// That part's name as it was then: "Bridge".
    public var slippedPartName: String?
    /// The runs once more after the part it slipped in held, as the run
    /// through was played: their ``RepRecord/id``s, in order.
    public var onceMoreRepIDs: [UUID] = []

    /// `repID` of `personID`, the run through `item` at `playedAt`, as
    /// `rating` says.
    public init(
        repID: UUID, personID: UUID, item: String, playedAt: Date, rating: ReviewRun.Rating
    ) {
        self.repID = repID
        self.personID = personID
        self.item = item
        self.playedAt = playedAt
        rate(rating)
    }

    /// What `rating` says of it, kept.
    func rate(_ rating: ReviewRun.Rating) {
        kind = rating.kind.rawValue
        partID = rating.part?.id
        partName = rating.part?.name
        fullSpeedBPM = rating.fullSpeedBPM
        ending = rating.ending.rawValue
        slippedPartID = rating.slippedIn?.id
        slippedPartName = rating.slippedIn?.name
    }

    /// The run through as the journal reads it back.
    var run: ReviewRun {
        ReviewRun(item: item, playedAt: playedAt, rating: rating)
    }

    /// What it played and how it went, as kept.
    var rating: ReviewRun.Rating {
        ReviewRun.Rating(
            kind: ReviewRun.Kind(rawValue: kind) ?? .review,
            part: ReviewRun.Part(id: partID, name: partName), fullSpeedBPM: fullSpeedBPM,
            ending: ReviewRun.Ending(rawValue: ending) ?? .missed,
            slippedIn: ReviewRun.Part(id: slippedPartID, name: slippedPartName))
    }
}

/// Version 24 adds ``KeptRunThrough``.
public enum JournalSchemaV24: VersionedSchema {
    /// 24.0.0.
    public static let versionIdentifier = Schema.Version(24, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV23.models + [KeptRunThrough.self]
    }
}

/// A review's run through its song: its first run, as it went.
public struct ReviewRun: Equatable, Sendable {
    /// What playing it once through was for.
    public enum Kind: String, Codable, Equatable, Sendable {
        /// A song the person can play, played to keep it.
        case review
        /// A song not yet learned, played once through as a performance:
        /// not a review of it.
        case playThrough
    }

    /// How it went.
    public enum Ending: String, Codable, Equatable, Sendable {
        /// Clean, start to finish.
        case clean
        /// Not clean, and not said whether it kept going: the person
        /// moved on before answering.
        case missed
        /// Not clean, but the person kept going to the end.
        case keptGoing
        /// The person stopped, or lost their place and sat out.
        case stopped
    }

    /// A part of the song: the one a run played, or where it slipped.
    public struct Part: Codable, Equatable, Sendable {
        /// The part's identity, its section's.
        public let id: String
        /// Its name: "Bridge".
        public let name: String

        /// The part `name`, of identity `id`.
        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }

        /// The part of identity `id`, called `name`; nil without one.
        init?(id: String?, name: String?) {
            guard let id else { return nil }
            self.init(id: id, name: name ?? "")
        }
    }

    /// What the session knows of a run through as it rates it, kept
    /// with ``Journal/keepRunThrough(_:ofRunAt:in:)``.
    public struct Rating: Codable, Equatable, Sendable {
        /// A review or a play-through.
        public var kind: Kind
        /// The one part it played; nil for the whole song.
        public var part: Part?
        /// The song's full speed, when known.
        public var fullSpeedBPM: Int?
        /// How it went, so far.
        public var ending: Ending
        /// The part where it slipped, once the person says.
        public var slippedIn: Part?

        /// A `kind` over `part` at `fullSpeedBPM`, ending `ending`,
        /// slipped in `slippedIn`.
        public init(
            kind: Kind, part: Part? = nil, fullSpeedBPM: Int? = nil, ending: Ending,
            slippedIn: Part? = nil
        ) {
            self.kind = kind
            self.part = part
            self.fullSpeedBPM = fullSpeedBPM
            self.ending = ending
            self.slippedIn = slippedIn
        }
    }

    /// Why a run through couldn't be kept.
    public enum Failure: Error, Equatable {
        /// The step's run, which the rating is of, isn't saved: its own
        /// save failed. Tried again once it is.
        case runNotSaved
    }

    /// What the review played, as the step keeps it: "song:Harbor Road".
    public let item: String
    /// When it was played.
    public let playedAt: Date
    /// A review or a play-through.
    public let kind: Kind
    /// The one part it played; nil for the whole song.
    public let part: Part?
    /// How it went.
    public let ending: Ending
    /// The part where it slipped, when the person said.
    public let slippedIn: Part?

    /// The run through `item` at `playedAt`, as `rating` says.
    public init(item: String, playedAt: Date, rating: Rating) {
        self.item = item
        self.playedAt = playedAt
        kind = rating.kind
        part = rating.part
        ending = rating.ending
        slippedIn = rating.slippedIn
    }

    /// Whether it reviewed the whole of a learned song: what says the
    /// song was kept up, or is fading.
    public var isWholeReview: Bool { kind == .review && part == nil }
}

extension Journal {
    /// Keeps `step`'s run through, its first rep, played at `playedAt`,
    /// as `rating` says: as soon as it is rated, and again as each
    /// question about it is answered. Throws
    /// ``ReviewRun/Failure/runNotSaved`` while that run isn't the step's
    /// first saved: its own save failed.
    public func keepRunThrough(
        _ rating: ReviewRun.Rating, ofRunAt playedAt: Date, in step: SessionStep
    ) throws {
        try write {
            guard let run = step.orderedReps.first, run.playedAt == playedAt else {
                throw ReviewRun.Failure.runNotSaved
            }
            guard let session = step.session, let personID = session.person?.id else { return }
            let runID = run.id
            if let kept = try context.fetch(
                FetchDescriptor<KeptRunThrough>(predicate: #Predicate { $0.repID == runID })
            ).first {
                kept.rate(rating)
            } else {
                let item = try details(of: session)[step.order]?.item ?? ""
                context.insert(
                    KeptRunThrough(
                        repID: runID, personID: personID, item: item, playedAt: run.playedAt,
                        rating: rating))
            }
        }
    }

    /// Keeps `step`'s last rep as a run once more, as its run through was
    /// played, after the part it slipped in held. Nothing for a step that
    /// kept no run through.
    public func keepOnceMore(in step: SessionStep) throws {
        try write {
            guard let kept = try keptRunThrough(of: step), let last = step.orderedReps.last,
                last.id != kept.repID, !kept.onceMoreRepIDs.contains(last.id)
            else { return }
            kept.onceMoreRepIDs.append(last.id)
        }
    }

    /// `step`'s runs once more after its run through: their
    /// ``RepRecord/id``s.
    public func onceMoreRepIDs(in step: SessionStep) throws -> Set<UUID> {
        Set(try keptRunThrough(of: step)?.onceMoreRepIDs ?? [])
    }

    /// The run through kept for `step`, its first rep; nil for a step
    /// that kept none: any but a review, one not played yet, or one from
    /// before run throughs were kept.
    func keptRunThrough(of step: SessionStep) throws -> KeptRunThrough? {
        guard step.kind == SessionStep.reviewKind, let first = step.orderedReps.first else {
            return nil
        }
        let runID = first.id
        return try context.fetch(
            FetchDescriptor<KeptRunThrough>(predicate: #Predicate { $0.repID == runID })
        ).first
    }

    /// `step`'s run through, its first rep, as its tally says it; nil when
    /// it kept none (``keptRunThrough(of:)``).
    func runThrough(of step: SessionStep) throws -> StepTally.RunThrough? {
        guard let kept = try keptRunThrough(of: step), let run = step.orderedReps.first else {
            return nil
        }
        let runID = run.id
        let guitarOff = try context.fetchCount(
            FetchDescriptor<GuitarOffRep>(predicate: #Predicate { $0.repID == runID }))
        let onceMore = step.orderedReps.filter { kept.onceMoreRepIDs.contains($0.id) }.map {
            StepTally.RunThrough.OnceMore(isClean: $0.isClean, tempoBPM: $0.tempoBPM)
        }
        return StepTally.RunThrough(
            kept.rating, tempoBPM: run.tempoBPM, isGuitarOff: guitarOff > 0, onceMore: onceMore)
    }

    /// `person`'s run throughs, oldest first: each review step's first
    /// rep, with what it played and how it went, in one fetch.
    public func reviewRuns(for person: Person) throws -> [ReviewRun] {
        let personID = person.id
        var descriptor = FetchDescriptor<KeptRunThrough>(
            predicate: #Predicate { $0.personID == personID })
        descriptor.sortBy = [SortDescriptor(\.playedAt)]
        return try context.fetch(descriptor).map(\.run)
    }

    /// Removes `person`'s run throughs, with the person.
    func removeRunThroughs(of person: Person) throws {
        let id = person.id
        try context.delete(model: KeptRunThrough.self, where: #Predicate { $0.personID == id })
    }
}

extension SessionStep {
    /// The kind a review step is kept as.
    static let reviewKind = "review"
}
