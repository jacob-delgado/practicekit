import Foundation
import PracticeVocabulary

/// A session as the folds read it: its stored fields copied as values,
/// and nothing worked out from them. No model, no section's name and no
/// calendar, but the day each rep counts for, which the adapter
/// supplies. Every decision about the values (what has no speed, what a
/// rep that didn't say covered, which steps play the song) is a fold's
/// (`RepFolds.swift`), where one implementation serves every reader.
/// The adapter copies only the steps that play the song, by the folds'
/// own rule: no fold reads another, and a history's scales, drills and
/// reviews, copied for nothing, slowed every reader of a whole history.
public struct SessionFacts: Equatable, Sendable {
    /// The session's identity.
    public var id: UUID
    /// When it started.
    public var startedAt: Date
    /// The song it worked on; nil for one on no song.
    public var song: SongID?
    /// Its steps, in order: from a session in the journal, those that
    /// play its song (``StepFacts/playsTheSessionsSong``).
    public var steps: [StepFacts]

    /// A session `id` begun at `startedAt` on `song`, of `steps` in order.
    public init(id: UUID, startedAt: Date, song: SongID?, steps: [StepFacts]) {
        self.id = id
        self.startedAt = startedAt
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
    /// The day it counts for, at its start, as the adapter supplies it.
    public var day: Date
    /// What it said it covered, as kept; nil when it didn't say, which a
    /// fold reads as its step's part.
    public var coverage: RepCoverage.Kind?
    /// The section it said it covered, by identity, as kept.
    public var coveredSection: SectionID?
    /// The loop it was played over, as kept.
    public var loop: RepLoop?

    /// A rep with these stored values, counting for `day`.
    public init(
        songSpeed: Double? = nil, metronomeBPM: Int? = nil, isClean: Bool, isColdRun: Bool = false,
        isGuitarOff: Bool = false, keyShiftSemitones: Int = 0, playedAt: Date, day: Date,
        coverage: RepCoverage.Kind? = nil, coveredSection: SectionID? = nil, loop: RepLoop? = nil
    ) {
        self.songSpeed = songSpeed
        self.metronomeBPM = metronomeBPM
        self.isClean = isClean
        self.isColdRun = isColdRun
        self.isGuitarOff = isGuitarOff
        self.keyShiftSemitones = keyShiftSemitones
        self.playedAt = playedAt
        self.day = day
        self.coverage = coverage
        self.coveredSection = coveredSection
        self.loop = loop
    }
}

extension SessionFacts {
    /// `session`'s stored values in the steps that play its song, each
    /// rep counting for its day as `calendar` starts it.
    public init(_ session: PracticeSession, calendar: Calendar) {
        self.init(session, song: session.songID, calendar: calendar)
    }

    /// `session`'s stored values in the steps that play its song, `song`
    /// as read already, each rep counting for its day as `calendar`
    /// starts it: none for a session on no song.
    init(_ session: PracticeSession, song: SongID?, calendar: Calendar) {
        var days = DayStarts(calendar: calendar)
        var steps: [StepFacts] = []
        for step in session.orderedSteps where song != nil && step.playsTheSessionsSong {
            var reps: [RepFacts] = []
            for rep in step.orderedReps {
                reps.append(RepFacts(rep, day: days.start(of: rep.playedAt)))
            }
            steps.append(StepFacts(step: step.step, part: step.itemSection?.sectionID, reps: reps))
        }
        self.init(id: session.id, startedAt: session.startedAt, song: song, steps: steps)
    }
}

extension RepFacts {
    /// `rep`'s stored values, counting for `day`.
    init(_ rep: RepRecord, day: Date) {
        self.init(
            songSpeed: rep.songSpeed, metronomeBPM: rep.metronomeBPM, isClean: rep.isClean,
            isColdRun: rep.isColdRun, isGuitarOff: rep.isGuitarOff,
            keyShiftSemitones: rep.keyShiftSemitones, playedAt: rep.playedAt, day: day,
            coverage: rep.coverageValue.flatMap(RepCoverage.Kind.init(rawValue:)),
            coveredSection: rep.coveredSection?.sectionID, loop: rep.loop)
    }

    /// `rep`'s stored values, counting for its day as `calendar` starts
    /// it.
    init(_ rep: RepRecord, calendar: Calendar) {
        self.init(rep, day: calendar.startOfDay(for: rep.playedAt))
    }
}

/// The start of each date's day, as a calendar starts it, worked out once
/// a day: a session's reps are nearly all on one day, and working it out
/// for each of a decade's reps cost a long read tens of milliseconds.
struct DayStarts {
    let calendar: Calendar
    private var last: DateInterval?

    init(calendar: Calendar) {
        self.calendar = calendar
    }

    /// The start of `date`'s day.
    mutating func start(of date: Date) -> Date {
        if let last, date >= last.start, date < last.end { return last.start }
        guard let day = calendar.dateInterval(of: .day, for: date) else {
            return calendar.startOfDay(for: date)
        }
        last = day
        return day.start
    }
}
