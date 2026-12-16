import Foundation
import SwiftData

/// A review's run through its song, its first rep, as rated: what it
/// played (a review or a play-through, of the song or one part of it),
/// at what full speed, and how it went. Kept as soon as it is rated, and
/// again as a miss says whether it kept going and where it slipped. The
/// song is its step's, and when it was played its rep's.
@Model
public final class RunThroughRecord {
    /// The identity.
    public var id = UUID()
    /// The run: its review step's first rep.
    public var rep: RepRecord
    /// What it was, as a ``ReviewRun/Kind`` raw value.
    public var kindValue = ReviewRun.Kind.review.rawValue
    /// The identity of the one part it played; nil for the whole song.
    public var partID: String?
    /// That part's name as it was then: "Verse".
    public var partName: String?
    /// The song's full speed then, when known.
    public var fullSpeedBPM: Int?
    /// How a run that wasn't clean went, as a ``ReviewRun/Ending`` raw
    /// value, once the person said: kept going or stopped. Nil for a clean
    /// run, and for a miss not yet said further.
    public var missValue: String?
    /// The identity of the part where it slipped, when the person said.
    public var slippedPartID: String?
    /// That part's name as it was then: "Bridge".
    public var slippedPartName: String?

    /// `rep`, the run through, as `rating` says.
    init(rep: RepRecord, rating: ReviewRun.Rating) {
        self.rep = rep
        rate(rating)
    }

    /// What `rating` says of it, kept.
    func rate(_ rating: ReviewRun.Rating) {
        kindValue = rating.kind.rawValue
        partID = rating.part?.id
        partName = rating.part?.name
        fullSpeedBPM = rating.fullSpeedBPM
        missValue =
            rating.ending == .keptGoing || rating.ending == .stopped
            ? rating.ending.rawValue : nil
        slippedPartID = rating.slippedIn?.id
        slippedPartName = rating.slippedIn?.name
    }

    /// How it went: clean as its rep was, or how the miss went.
    var ending: ReviewRun.Ending {
        rep.isClean ? .clean : missValue.flatMap(ReviewRun.Ending.init(rawValue:)) ?? .missed
    }

    /// What it played and how it went, as kept.
    var rating: ReviewRun.Rating {
        ReviewRun.Rating(
            kind: ReviewRun.Kind(rawValue: kindValue) ?? .review,
            part: ReviewRun.Part(id: partID, name: partName), fullSpeedBPM: fullSpeedBPM,
            ending: ending, slippedIn: ReviewRun.Part(id: slippedPartID, name: slippedPartName))
    }

    /// The run through as the journal reads it back: what its step
    /// reviewed, and when.
    var run: ReviewRun {
        ReviewRun(item: rep.step.item?.key ?? "", playedAt: rep.playedAt, rating: rating)
    }
}

/// A review's run through its song: its first run, as it went.
public struct ReviewRun: Equatable, Sendable {
    /// What playing it once through was for.
    public enum Kind: String, CaseIterable, Codable, Equatable, Sendable {
        /// A song the person can play, played to keep it.
        case review
        /// A song not yet learned, played once through as a performance:
        /// not a review of it.
        case playThrough
    }

    /// How it went.
    public enum Ending: String, CaseIterable, Codable, Equatable, Sendable {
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
            if let kept = run.runThrough {
                kept.rate(rating)
            } else {
                let kept = RunThroughRecord(rep: run, rating: rating)
                context.insert(kept)
                run.runThrough = kept
            }
        }
    }

    /// Keeps `step`'s last rep as a run once more, as its run through was
    /// played, after the part it slipped in held. Nothing for a step that
    /// kept no run through.
    public func keepOnceMore(in step: SessionStep) throws {
        try write {
            guard step.runThrough != nil, let last = step.orderedReps.last,
                last.runThrough == nil
            else { return }
            last.isOnceMore = true
        }
    }

    /// `step`'s run through, its first rep, as its tally says it; nil when
    /// it kept none.
    func runThrough(of step: SessionStep) -> StepTally.RunThrough? {
        guard let kept = step.runThrough else { return nil }
        let onceMore = step.orderedReps.filter(\.isOnceMore).map {
            StepTally.RunThrough.OnceMore(isClean: $0.isClean, tempoBPM: $0.tempoBPM)
        }
        return StepTally.RunThrough(
            kept.rating, tempoBPM: kept.rep.tempoBPM, isGuitarOff: kept.rep.isGuitarOff,
            onceMore: onceMore)
    }

    /// `person`'s run throughs, oldest first: each review step's first
    /// rep, with what it played and how it went, in one fetch.
    public func reviewRuns(for person: Person) throws -> [ReviewRun] {
        let id = person.persistentModelID
        let kept = try context.fetch(
            FetchDescriptor<RunThroughRecord>(
                predicate: #Predicate { $0.rep.step.session.person.persistentModelID == id }))
        return kept.map(\.run).sorted { $0.playedAt < $1.playedAt }
    }
}

extension SessionStep {
    /// The run through it kept, its first rep's; nil for a step that kept
    /// none: any but a review, or one not played yet.
    var runThrough: RunThroughRecord? {
        guard kind == .review else { return nil }
        return orderedReps.first?.runThrough
    }
}
