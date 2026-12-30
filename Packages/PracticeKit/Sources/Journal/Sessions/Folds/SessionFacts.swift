import Foundation
import PracticeVocabulary

/// A session as the folds read it: its stored fields copied as values,
/// and nothing worked out from them. No model, no section's name and no
/// calendar: every fold counts the session's reps on its day, the day it
/// counts for, which no rep has apart from it. Every decision about the
/// values (what has no speed, what a rep that didn't say covered, which
/// steps play the song) is a fold's (`RepFolds.swift`), where one
/// implementation serves every reader.
/// The adapter copies only the steps that play the song, by the folds'
/// own rule: no fold reads another, and a history's scales, drills and
/// reviews, copied for nothing, slowed every reader of a whole history.
public struct SessionFacts: Equatable, Sendable {
    /// The session's identity.
    public var id: UUID
    /// When it started.
    public var startedAt: Date
    /// The day it counts for, where it began: its reps' day, past
    /// midnight too.
    public var day: DayNumber
    /// The song it worked on; nil for one on no song.
    public var song: SongID?
    /// Its steps, in order: from a session in the journal, those that
    /// play its song (``StepFacts/playsTheSessionsSong``).
    public var steps: [StepFacts]

    /// A session `id` begun at `startedAt`, counting for `day`, on
    /// `song`, of `steps` in order.
    public init(id: UUID, startedAt: Date, day: DayNumber, song: SongID?, steps: [StepFacts]) {
        self.id = id
        self.startedAt = startedAt
        self.day = day
        self.song = song
        self.steps = steps
    }
}

/// A step as the folds read it: the step of the method it played, its
/// part, and its reps in the order played.
public struct StepFacts: Equatable, Sendable {
    /// The step of the method it played.
    public var step: MethodStep
    /// The section it worked on, by identity; nil for the whole song, or
    /// a step on no song.
    public var part: SectionID?
    /// Its reps, in the order played.
    public var reps: [RepFacts]

    /// A step of `step` on `part`, with `reps` in the order played.
    public init(step: MethodStep, part: SectionID? = nil, reps: [RepFacts]) {
        self.step = step
        self.part = part
        self.reps = reps
    }
}

/// A rep as the folds read it: what the journal stored, as stored.
public struct RepFacts: Equatable, Sendable {
    /// The share of its song's full speed it was played at, as stored:
    /// nil when it wasn't kept, and 0 or less as it was kept.
    public var songSpeed: Double?
    /// The metronome's tempo it was played to, as stored.
    public var metronomeBPM: Int?
    /// Whether it was clean.
    public var isClean: Bool
    /// Whether it was the cold run.
    public var isColdRun: Bool
    /// Whether the song's guitar part was left out.
    public var isGuitarOff: Bool
    /// How far Key moved the song, in semitones.
    public var keyShiftSemitones: Int
    /// When it was played.
    public var playedAt: Date
    /// What it said it covered, as kept; nil when it didn't say, which a
    /// fold reads as its step's part.
    public var coverage: RepCoverage.Kind?
    /// The section it said it covered, by identity, as kept.
    public var coveredSection: SectionID?
    /// The loop it was played over, as kept.
    public var loop: RepLoop?

    /// A rep with these stored values.
    public init(
        songSpeed: Double? = nil, metronomeBPM: Int? = nil, isClean: Bool, isColdRun: Bool = false,
        isGuitarOff: Bool = false, keyShiftSemitones: Int = 0, playedAt: Date,
        coverage: RepCoverage.Kind? = nil, coveredSection: SectionID? = nil, loop: RepLoop? = nil
    ) {
        self.songSpeed = songSpeed
        self.metronomeBPM = metronomeBPM
        self.isClean = isClean
        self.isColdRun = isColdRun
        self.isGuitarOff = isGuitarOff
        self.keyShiftSemitones = keyShiftSemitones
        self.playedAt = playedAt
        self.coverage = coverage
        self.coveredSection = coveredSection
        self.loop = loop
    }
}

/// A run through a review kept, as the folds read it: the song its step
/// reviewed, which may be another than its session's, the day its
/// session counts for, and its rating's stored values. What counts as a
/// whole review, and as one that stopped, is the review fold's
/// (``ReviewFold``).
public struct RunFacts: Hashable, Sendable {
    /// The song the review played.
    public var song: SongID
    /// The day its session counts for.
    public var day: DayNumber
    /// When it was played: its rep's moment.
    public var playedAt: Date
    /// A review or a play-through.
    public var kind: ReviewRun.Kind
    /// The one part it played, by identity; nil for the whole song.
    public var part: SectionID?
    /// Whether its rep was clean.
    public var isClean: Bool
    /// How a miss went, as kept; nil while not said, and for a clean run.
    public var miss: ReviewRun.Ending?

    /// A run through `song` in a session counting for `day`, played at
    /// `playedAt`, rated a `kind` over `part`, clean or not, a miss that
    /// went as `miss`.
    public init(
        song: SongID, day: DayNumber, playedAt: Date, kind: ReviewRun.Kind = .review,
        part: SectionID? = nil, isClean: Bool = true, miss: ReviewRun.Ending? = nil
    ) {
        self.song = song
        self.day = day
        self.playedAt = playedAt
        self.kind = kind
        self.part = part
        self.isClean = isClean
        self.miss = miss
    }
}

extension SessionFacts {
    /// `session`'s stored values in the steps that play its song, on its
    /// day.
    public init(_ session: PracticeSession) {
        self.init(session, song: session.songID)
    }

    /// `session`'s stored values in the steps that play its song, `song`
    /// as read already, on its day: none for a session on no song.
    init(_ session: PracticeSession, song: SongID?) {
        let steps = session.orderedSteps.compactMap { step -> StepFacts? in
            guard song != nil, step.playsTheSessionsSong else { return nil }
            return StepFacts(step)
        }
        self.init(
            id: session.id, startedAt: session.startedAt, day: session.day, song: song,
            steps: steps)
    }

    /// `step`'s stored values alone, in its session, on its day: none for
    /// a step that doesn't play its session's song, or one on no song.
    init(of step: SessionStep) {
        let session = step.session
        let song = session.songID
        self.init(
            id: session.id, startedAt: session.startedAt, day: session.day, song: song,
            steps: song != nil && step.playsTheSessionsSong ? [StepFacts(step)] : [])
    }
}

extension StepFacts {
    /// `step`'s stored values.
    init(_ step: SessionStep) {
        self.init(
            step: step.step, part: step.itemSection?.sectionID,
            reps: step.orderedReps.map(RepFacts.init))
    }
}

extension RepFacts {
    /// `rep`'s stored values.
    init(_ rep: RepRecord) {
        self.init(
            songSpeed: rep.songSpeed, metronomeBPM: rep.metronomeBPM, isClean: rep.isClean,
            isColdRun: rep.isColdRun, isGuitarOff: rep.isGuitarOff,
            keyShiftSemitones: rep.keyShiftSemitones, playedAt: rep.playedAt,
            coverage: rep.coverageValue.flatMap(RepCoverage.Kind.init(rawValue:)),
            coveredSection: rep.coveredSection?.sectionID, loop: rep.loop)
    }
}

extension RunFacts {
    /// The run through kept in `step`, its first rep's, of the song the
    /// step reviewed, on its session's day; nil for a step that kept
    /// none, or reviews no song.
    init?(keptIn step: SessionStep) {
        guard let run = step.runThrough, let song = step.reviewedSong?.songID else { return nil }
        self.init(
            song: song, day: step.session.day, playedAt: run.rep.playedAt,
            kind: ReviewRun.Kind(rawValue: run.kindValue) ?? .review, part: run.part?.sectionID,
            isClean: run.rep.isClean, miss: run.missValue.flatMap(ReviewRun.Ending.init(rawValue:)))
    }

    /// The runs through kept in `session`'s review steps, in their order.
    static func kept(in session: PracticeSession) -> [RunFacts] {
        session.orderedSteps.compactMap(RunFacts.init(keptIn:))
    }

    /// The runs through kept in `steps`, oldest first: by when each was
    /// played, then by its session's start and its step's place, so runs
    /// at one moment go in one order wherever they are read.
    static func oldestFirst(in steps: some Sequence<SessionStep>) -> [RunFacts] {
        steps.compactMap { step in
            RunFacts(keptIn: step).map {
                (run: $0, session: step.session.startedAt, order: step.order)
            }
        }
        .sorted {
            ($0.run.playedAt, $0.session, $0.order) < ($1.run.playedAt, $1.session, $1.order)
        }
        .map(\.run)
    }
}
