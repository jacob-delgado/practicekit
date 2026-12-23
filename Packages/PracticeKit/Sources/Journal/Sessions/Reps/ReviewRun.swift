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
    /// One kept after its session ended folds its day's summaries and
    /// counts its song's whole reviews afresh.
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
            if let kept = run.keptRunThrough {
                kept.rate(rating, parts: parts)
            } else {
                // A rating a write rolled back may still be linked
                // (isRolledBackInsert), and a link to it refuses another.
                run.runThrough = nil
                let kept = RunThroughRecord(rep: run)
                context.insert(kept)
                kept.rate(rating, parts: parts)
                run.runThrough = kept
            }
            try rederiveIfEnded(step.session)
            if step.session.endedAt != nil, let song = step.reviewedSong {
                try refreshReviewFacts(of: song, for: step.session.person)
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
                last.keptRunThrough == nil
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
}

extension SessionStep {
    /// The run through it kept, its first rep's; nil for a step that kept
    /// none: any but a review, or one not played yet.
    var runThrough: RunThroughRecord? {
        guard kind == .review else { return nil }
        return orderedReps.first?.keptRunThrough
    }
}

/// How a person's runs through one song went lately: its latest run
/// through, and its latest whole reviews.
public struct SongReviews: Equatable, Sendable {
    /// Its latest run through: a review or a play-through, of the whole
    /// song or one part; nil with none.
    public let latest: ReviewRun?
    /// When its whole song was last reviewed, since the date asked; nil
    /// if it wasn't.
    public let lastReviewed: Date?
    /// How many of those latest whole reviews stopped before the end, in
    /// a row.
    public let stoppedInARow: Int

    /// `latest`, with the whole song last reviewed at `lastReviewed`, the
    /// latest `stoppedInARow` of those reviews stopped.
    public init(latest: ReviewRun?, lastReviewed: Date?, stoppedInARow: Int) {
        self.latest = latest
        self.lastReviewed = lastReviewed
        self.stoppedInARow = stoppedInARow
    }

    /// No run through at all.
    static let none = SongReviews(latest: nil, lastReviewed: nil, stoppedInARow: 0)
}

/// How a song's whole reviews since it was learned went lately: when it
/// was last reviewed, and how many of the latest stopped in a row. What
/// Today orders a person's reviews by.
public struct WholeReviews: Equatable, Sendable {
    /// When the whole song was last reviewed, since the date asked; nil if
    /// it wasn't.
    public let lastReviewed: Date?
    /// How many of those latest whole reviews stopped before the end, in
    /// a row.
    public let stoppedInARow: Int

    /// The whole song last reviewed at `lastReviewed`, the latest
    /// `stoppedInARow` of those reviews stopped.
    public init(lastReviewed: Date?, stoppedInARow: Int) {
        self.lastReviewed = lastReviewed
        self.stoppedInARow = stoppedInARow
    }
}

/// One song's runs through taken newest first, until nothing older can
/// change what they say: its first whole review that didn't stop, or one
/// before `since`.
private struct ReviewTally {
    let since: Date?
    private(set) var latest: ReviewRun?
    private(set) var lastReviewed: Date?
    private(set) var stopped = 0
    private(set) var isSettled = false

    init(since: Date?) {
        self.since = since
    }

    /// Takes `run`, older than any taken: its runs come newest first.
    /// ``Journal/wholeReviews(ofSongs:for:before:)`` keeps that page by
    /// page, sorting a page's runs and walking sessions by their start,
    /// which holds while one person's sessions don't overlap in time.
    mutating func take(_ run: ReviewRun) {
        guard !isSettled else { return }
        latest = latest ?? run
        guard run.isWholeReview else { return }
        if let since, run.playedAt < since {
            isSettled = true
            return
        }
        lastReviewed = lastReviewed ?? run.playedAt
        if run.ending == .stopped { stopped += 1 } else { isSettled = true }
    }

    /// Whether its whole reviews are settled with every run through
    /// played at `moment` or later taken: none older counts.
    func wholeIsSettled(past moment: Date) -> Bool {
        isSettled || since.map { moment < $0 } == true
    }

    var song: SongReviews {
        SongReviews(latest: latest, lastReviewed: lastReviewed, stoppedInARow: stopped)
    }

    var whole: WholeReviews { WholeReviews(lastReviewed: lastReviewed, stoppedInARow: stopped) }
}

extension Journal {
    /// How many of a song's run throughs a page of
    /// ``reviews(ofSong:for:since:before:)`` reads: its latest whole
    /// review usually didn't stop.
    private static let reviewsPage = 5

    /// How `person`'s runs through `song` before `date` went lately: the
    /// latest, of any kind, and of its whole reviews since `since` (ever,
    /// when nil), when it was last reviewed and how many of the latest
    /// stopped in a row. Reads the song's run throughs newest first, a few
    /// at a time, back to the first whole review that didn't stop.
    public func reviews(
        ofSong song: SongID, for person: Person, since: Date?, before date: Date
    ) throws -> SongReviews {
        guard let wanted = try runThroughs(of: song, for: person, from: .distantPast, to: date)
        else { return .none }
        var tally = ReviewTally(since: since)
        try readNewestFirst(
            Self.reviewsPage, at: \.rep.playedAt, fetch: wanted.newestFirst
        ) { page in
            for run in page.map(\.run) { tally.take(run) }
            return tally.isSettled ? .stop : .goOn
        }
        return tally.song
    }

    /// How many sessions a page of ``wholeReviews(ofSongs:for:before:)``
    /// reads: a few weeks of daily practice.
    private static let learnedReviewsPage = 25

    /// How `person`'s whole reviews of each of `songs` before `date` went
    /// lately, each since its date in `songs` (ever, when nil), as
    /// ``reviews(ofSong:for:since:before:)`` says of one: one walk of the
    /// person's sessions newest first, a page at a time, reading each
    /// page's runs through, until each song has its first whole review
    /// that didn't stop, or the walk has passed its date. A walk as long
    /// as the review rotation, however many songs there are.
    public func wholeReviews(
        ofSongs songs: [SongID: Date?], for person: Person, before date: Date
    ) throws -> [SongID: WholeReviews] {
        var tallies = songs.mapValues(ReviewTally.init(since:))
        try readNewestFirst(
            Self.learnedReviewsPage, at: \.startedAt,
            fetch: { Self.sessions(of: person, before: date, past: $0) },
            each: { sessions in
                for (song, run) in try runsThrough(in: sessions) { tallies[song]?.take(run) }
                guard let oldest = sessions.last?.startedAt else { return .stop }
                return tallies.values.allSatisfy { $0.wholeIsSettled(past: oldest) } ? .stop : .goOn
            })
        return tallies.mapValues(\.whole)
    }

    /// The fetch of `person`'s sessions begun before `date`, past
    /// `cursor`, newest first: begun, finished or not, as a single song's
    /// reviews are read.
    private static func sessions(
        of person: Person, before date: Date, past cursor: PageCursor<PersistentIdentifier>
    ) -> FetchDescriptor<PracticeSession> {
        let personID = person.persistentModelID
        let (edge, readAtIt) = (cursor.edge, cursor.readAtIt)
        return FetchDescriptor(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.startedAt < date
                    && $0.startedAt <= edge && !readAtIt.contains($0.persistentModelID)
            },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
    }

    /// The runs through kept in `sessions`, each with its song, newest
    /// first: their review steps with their reps, in one fetch.
    private func runsThrough(in sessions: [PracticeSession]) throws -> [(SongID, ReviewRun)] {
        let ids = sessions.map(\.persistentModelID)
        let review = MethodStep.review.rawValue
        var steps = FetchDescriptor<SessionStep>(
            predicate: #Predicate {
                ids.contains($0.session.persistentModelID) && $0.stepValue == review
                    && $0.reviewedSong != nil
            })
        steps.relationshipKeyPathsForPrefetching = [\.reps]
        return try context.fetch(steps)
            .compactMap { step in
                guard let song = step.reviewedSong?.songID, let kept = step.runThrough else {
                    return nil
                }
                return (song, kept.run)
            }
            .sorted { $0.1.playedAt > $1.1.playedAt }
    }

    /// `person`'s runs through `song` played in `interval`, oldest first.
    public func reviewRuns(
        ofSong song: SongID, for person: Person, in interval: DateInterval
    ) throws -> [ReviewRun] {
        guard
            let wanted = try runThroughs(
                of: song, for: person, from: interval.start, to: interval.end)
        else { return [] }
        return try context.fetch(wanted.newestFirst()).map(\.run).reversed()
    }

    /// `person`'s runs through `song` played from `start` until `end`,
    /// through the review steps that played the song, by their own link,
    /// so only its runs are read; nil for a song the journal doesn't know.
    private func runThroughs(
        of song: SongID, for person: Person, from start: Date, to end: Date
    ) throws -> RunThroughsWanted? {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return nil }
        let personID = person.persistentModelID
        let steps = try context.fetchIdentifiers(
            FetchDescriptor<SessionStep>(
                predicate: #Predicate {
                    $0.reviewedSong?.persistentModelID == recordID
                        && $0.session.person.persistentModelID == personID
                }))
        return RunThroughsWanted(steps: steps, start: start, end: end)
    }
}

/// The run throughs played in some steps from a start until an end.
private struct RunThroughsWanted {
    let steps: [PersistentIdentifier]
    let start: Date
    let end: Date

    /// The fetch of those past `cursor`, newest first: played no later
    /// than its edge, but those it read there; all of them with none.
    func newestFirst(
        past cursor: PageCursor<PersistentIdentifier> = PageCursor(from: .distantFuture)
    ) -> FetchDescriptor<RunThroughRecord> {
        let (steps, start, end) = (steps, start, end)
        let (edge, readAtIt) = (cursor.edge, cursor.readAtIt)
        return FetchDescriptor<RunThroughRecord>(
            predicate: #Predicate {
                steps.contains($0.rep.step.persistentModelID) && $0.rep.playedAt >= start
                    && $0.rep.playedAt < end && $0.rep.playedAt <= edge
                    && !readAtIt.contains($0.persistentModelID)
            },
            sortBy: [SortDescriptor(\.rep.playedAt, order: .reverse)])
    }
}
