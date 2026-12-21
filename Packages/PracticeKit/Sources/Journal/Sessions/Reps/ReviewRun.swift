import Foundation
import PracticeVocabulary
import SwiftData

/// A review's run through its song, its first rep, as rated: what it
/// played (a review or a play-through, of the song or one part of it),
/// and how it went; at what share of full speed is its rep's. Kept as soon as it is rated, and
/// again as a miss says whether it kept going and where it slipped. The
/// song is its step's, and when it was played its rep's.
@Model
final class RunThroughRecord {
    /// The identity.
    var id = UUID()
    /// The run: its review step's first rep.
    var rep: RepRecord
    /// What it was, as a ``ReviewRun/Kind`` raw value.
    var kindValue = ReviewRun.Kind.review.rawValue
    /// The one part it played, one way; nil for the whole song.
    var part: SectionRecord?
    /// How a run that wasn't clean went, as a ``ReviewRun/Ending`` raw
    /// value, once the person said: kept going or stopped. Nil for a clean
    /// run, and for a miss not yet said further.
    var missValue: String?
    /// The part where it slipped, one way, when the person said.
    var slippedPart: SectionRecord?

    /// `rep`, the run through.
    init(rep: RepRecord) {
        self.rep = rep
    }

    /// What `rating` says of it, kept, its parts as `parts` found them.
    func rate(_ rating: ReviewRun.Rating, parts: Parts) {
        kindValue = rating.kind.rawValue
        part = parts.played
        missValue =
            rating.ending == .keptGoing || rating.ending == .stopped
            ? rating.ending.rawValue : nil
        slippedPart = parts.slippedIn
    }

    /// The records of a rating's parts.
    struct Parts {
        let played: SectionRecord?
        let slippedIn: SectionRecord?
    }

    /// How it went: clean as its rep was, or how the miss went.
    var ending: ReviewRun.Ending {
        rep.isClean ? .clean : missValue.flatMap(ReviewRun.Ending.init(rawValue:)) ?? .missed
    }

    /// What it played and how it went, as kept.
    var rating: ReviewRun.Rating {
        ReviewRun.Rating(
            kind: ReviewRun.Kind(rawValue: kindValue) ?? .review,
            part: part.map(ReviewRun.Part.init), ending: ending,
            slippedIn: slippedPart.map(ReviewRun.Part.init))
    }

    /// The run through as the journal reads it back: what its step
    /// reviewed, and when.
    var run: ReviewRun {
        ReviewRun(item: rep.step.item?.key ?? "", playedAt: rep.playedAt, rating: rating)
    }
}

/// A part a run through was rated with, as the journal has it when the
/// rating is kept.
private enum RatedPart: Equatable {
    /// None said: the whole song played, or no slip said.
    case none
    /// The part, by its record.
    case kept(SectionRecord)
    /// Removed since it was chosen, while nothing named it, so the
    /// journal no longer has it.
    case removed

    /// The part's record; nil for none, or one removed.
    var record: SectionRecord? {
        if case .kept(let record) = self { record } else { nil }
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
        /// The part's identity, its section's: all a run keeps of it.
        public let id: SectionID
        /// Its name, as the section is called now: "Bridge".
        public let name: String

        /// The part `name`, of identity `id`.
        public init(id: SectionID, name: String) {
            self.id = id
            self.name = name
        }

        /// The part `section` is, called as it is now.
        init(_ section: SectionRecord) {
            self.init(id: section.sectionID, name: section.name)
        }
    }

    /// What the session knows of a run through as it rates it, kept
    /// with ``Journal/keepRunThrough(_:ofRunAt:in:)``.
    public struct Rating: Codable, Equatable, Sendable {
        /// A review or a play-through.
        public var kind: Kind
        /// The one part it played; nil for the whole song.
        public var part: Part?
        /// How it went, so far.
        public var ending: Ending
        /// The part where it slipped, once the person says.
        public var slippedIn: Part?

        /// A `kind` over `part`, ending `ending`, slipped in `slippedIn`.
        public init(kind: Kind, part: Part? = nil, ending: Ending, slippedIn: Part? = nil) {
            self.kind = kind
            self.part = part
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
    /// first saved: its own save failed. A part not of the step's song is
    /// refused (``Journal/Failure/sectionUnknown``). A part removed since,
    /// in another window, while nothing named it, never fails the save: a
    /// slip in one is kept without its part, and a run through one isn't
    /// kept, as no part reads as the whole song; its run is still counted.
    public func keepRunThrough(
        _ rating: ReviewRun.Rating, ofRunAt playedAt: Date, in step: SessionStep
    ) throws {
        try write {
            guard let run = step.orderedReps.first, run.playedAt == playedAt else {
                throw ReviewRun.Failure.runNotSaved
            }
            let played = try part(rating.part, of: step)
            if played == .removed { return }
            let parts = RunThroughRecord.Parts(
                played: played.record, slippedIn: try part(rating.slippedIn, of: step).record)
            if let kept = run.runThrough {
                kept.rate(rating, parts: parts)
            } else {
                let kept = RunThroughRecord(rep: run)
                context.insert(kept)
                kept.rate(rating, parts: parts)
                run.runThrough = kept
            }
        }
    }

    /// `part`, a part of `step`'s song, as the journal has it now. A part
    /// of another song is refused (``Journal/Failure/sectionUnknown``).
    private func part(_ part: ReviewRun.Part?, of step: SessionStep) throws -> RatedPart {
        guard let part else { return .none }
        if let record = try sectionRecord(part.id, of: step.playedSong) { return .kept(record) }
        guard try sectionRecord(part.id) == nil else { throw Failure.sectionUnknown }
        return .removed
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
            kept.rating, tempoBPM: kept.rep.tempoBPM,
            fullSpeedBPM: step.playedSong?.tempo.fullSpeedBPM, isGuitarOff: kept.rep.isGuitarOff,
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
