import Foundation
import PracticeVocabulary
import SwiftData

/// One guided practice session: what was planned, when it ran, how it
/// ended and how it felt. Totals (time, streaks) are computed from its
/// steps and reps.
@Model
public final class PracticeSession {
    #Index<PracticeSession>([\.person, \.startedAt], [\.person, \.dayValue])

    /// How hard a session, a song or a lesson felt: about right is hard
    /// but doable, some runs clean and some not, which is where practice
    /// works.
    public enum Feeling: String, CaseIterable, Sendable {
        case tooHard, aboutRight, tooEasy

        /// How hard it felt, in a word: "Too Hard", "About Right", "Too
        /// Easy".
        public var word: String {
            switch self {
            case .tooHard: "Too Hard"
            case .aboutRight: "About Right"
            case .tooEasy: "Too Easy"
            }
        }

        /// The word as it reads inside a sentence: "Felt about right."
        public var wordInSentence: String { word.lowercased() }
    }

    /// The identity, also sent in reports so a session imported twice is
    /// stored once.
    public internal(set) var id = UUID()
    /// Who practiced, one way.
    public internal(set) var person: Person
    /// The song worked on, one way.
    var song: SongRecord?
    /// When the session started.
    public internal(set) var startedAt = Date.now
    /// The day it counts for, as a ``DayNumber`` raw value: the day it
    /// began, in the time zone it began in.
    var dayValue: Int
    /// When it ended; nil while it runs.
    public internal(set) var endedAt: Date?
    /// How it ended, as an ``Ending`` raw value: set exactly when
    /// ``endedAt`` is.
    var endingValue: String?
    /// Seconds spent paused.
    public internal(set) var pausedSeconds = 0.0
    /// Seconds spent tuning, pauses left out: kept at each move to another
    /// step while it runs, and as it ends. Its practiced time leaves them
    /// out.
    public internal(set) var tuningSeconds = 0.0
    /// How it felt, as a ``Feeling`` raw value.
    var feelingValue: String?
    /// The person's note.
    public internal(set) var note = ""
    /// Its steps, in order.
    @Relationship(deleteRule: .cascade, inverse: \SessionStep.session)
    var steps: [SessionStep]? = []
    /// Each time the coach offered help in it.
    @Relationship(deleteRule: .cascade, inverse: \HelpShown.session)
    var helpShown: [HelpShown]? = []
    /// Each suggestion taken in it.
    @Relationship(deleteRule: .cascade, inverse: \HelpTaken.session)
    var helpTaken: [HelpTaken]? = []

    /// A session for `person` on `song`, begun at `startedAt` on its day
    /// in `calendar`'s time zone.
    init(person: Person, song: SongRecord?, startedAt: Date, in calendar: Calendar) {
        self.person = person
        self.song = song
        self.startedAt = startedAt
        dayValue = DayNumber(startedAt, in: calendar).rawValue
    }

    /// The day it counts for: the day it began, in the time zone it began
    /// in, wherever it is read after.
    public var day: DayNumber { DayNumber(kept: dayValue) }

    /// The minutes the person said they would practice: their timed
    /// steps', so tuning, which isn't practice, is left out, as
    /// ``practicedSeconds`` leaves it out, and the two compare.
    public var plannedMinutes: Int {
        (steps ?? []).filter(\.kind.isTimed).map(\.plannedMinutes).reduce(0, +)
    }

    /// The song worked on.
    public var songID: SongID? { song?.songID }

    /// Whether it runs, or how and when it ended.
    public var state: State {
        guard let endedAt, let ending = endingValue.flatMap(Ending.init) else { return .running }
        return .ended(ending, at: endedAt)
    }

    /// How it ended; nil while it runs.
    public var ending: Ending? {
        if case .ended(let ending, _) = state { ending } else { nil }
    }

    /// How it felt.
    public internal(set) var feeling: Feeling? {
        get { feelingValue.flatMap(Feeling.init) }
        set { feelingValue = newValue?.rawValue }
    }

    /// The steps in their order.
    public var orderedSteps: [SessionStep] {
        (steps ?? []).sorted { $0.order < $1.order }
    }

    /// Seconds practiced, once ended: its time less its pauses and its
    /// tuning, which isn't practice; none for a session that only tuned.
    /// The one figure of a session's practice, which the day's minutes and
    /// the streak, the Journal page, Progress, Session Saved and reports
    /// read.
    public var practicedSeconds: Double? {
        endedAt.map { max(0, $0.timeIntervalSince(startedAt) - pausedSeconds - tuningSeconds) }
    }

    /// Whether it counts toward a practice day: ended, with practiced
    /// time in it. A session that only tuned doesn't, for the Journal
    /// page's days, the streak and the week's marks, the blocks, the
    /// first day practiced or a report's days.
    public var countsAsPractice: Bool { (practicedSeconds ?? 0) > 0 }

    /// Whether it ended early as the app kept it, so its practiced time
    /// holds its pauses: by Stop, or as the app ended it (a Quit, its
    /// window closing, its person removed), each of which leaves the step
    /// on as it ends. Not one the app crashed or was forced to quit in,
    /// ended at the next launch, whose step on was never left
    /// (``SessionStep/timeTaken`` unknown), so what its paced steps leave
    /// can't be told to be one step's own, though a step left just before
    /// may end as it does.
    var wasStoppedOrQuit: Bool {
        switch ending {
        case .stopped: true
        case .interrupted: !orderedSteps.contains { $0.timeTaken == .unknown }
        case .finished, nil: false
        }
    }
}

/// One step of a session and what happened in it: the step of the method
/// it played, what it worked on, and its reps.
@Model
public final class SessionStep {
    /// The identity.
    public internal(set) var id = UUID()
    /// The session it belongs to.
    public internal(set) var session: PracticeSession
    /// Its place in the session, from 0.
    public internal(set) var order = 0
    /// The step of the method it played, as a ``MethodStep`` raw value.
    var stepValue = MethodStep.song.rawValue
    /// The minutes planned for it.
    public internal(set) var plannedMinutes = 0
    /// When it was first started, if it was.
    public internal(set) var startedAt: Date?
    /// When it was last left; nil while it's on, come back to or not.
    public internal(set) var endedAt: Date?
    /// The seconds it took with the pauses left out, kept as its session
    /// ends: what Progress counts as early, on time or over. Nil while
    /// the session runs, and for a step never entered or cut short,
    /// which isn't paced.
    public internal(set) var actualSeconds: Double?
    /// The part of the song it worked on, one way; nil for the whole
    /// song, or a step on no song.
    var itemSection: SectionRecord?
    /// The scale, chord change or warm-up exercise it worked on, by its
    /// id in Practice's catalogs.
    public internal(set) var itemID: String?
    /// The song a review step played, one way.
    var reviewedSong: SongRecord?
    /// Every rep played in it.
    @Relationship(deleteRule: .cascade, inverse: \RepRecord.step)
    var reps: [RepRecord]? = []

    /// Step `order` of `session`, `step` for `plannedMinutes`.
    init(session: PracticeSession, order: Int, step: MethodStep, plannedMinutes: Int) {
        self.session = session
        self.order = order
        stepValue = step.rawValue
        self.plannedMinutes = plannedMinutes
    }

    /// The step of the method it played.
    public var step: MethodStep { MethodStep(rawValue: stepValue) ?? .song }

    /// The kind of step it is shown as.
    public var kind: StepKind { step.kind }

    /// The reps in the order they were played.
    public var orderedReps: [RepRecord] {
        (reps ?? []).sorted { $0.playedAt < $1.playedAt }
    }

    /// The seconds planned for it.
    public var plannedSeconds: Double { Double(plannedMinutes * 60) }
}

extension SessionStep {
    /// Whether the person reached it: entered, or with reps. Planned
    /// isn't practiced.
    var wasReached: Bool { startedAt != nil || !orderedReps.isEmpty }

    /// What the step's time is known to be, as the journal words a step
    /// with nothing marked in it: paced, with the pauses left out, where
    /// its session kept its time (``actualSeconds``); else at most its
    /// span from its first start to when it was last left or its session
    /// ended, for a step passed through in under 5 seconds, cut short by a
    /// stop, a Quit or its window closing, or left in a session the app
    /// crashed or was forced to quit in; unknown for the step such a
    /// session was on, whose span ends at the last thing it kept, as the
    /// session ends at the next launch.
    public var timeTaken: KeptStepTime {
        if let actualSeconds { return .paced(actualSeconds) }
        if endedAt == nil, startedAt != nil, session.ending == .interrupted { return .unknown }
        return .atMost(secondsSpent)
    }

    /// Whether its session was stopped or quit on it
    /// (``PracticeSession/wasStoppedOrQuit``), which leaves the step as
    /// the session ends, unpaced.
    var wasCutShortByAStopOrQuit: Bool {
        guard session.wasStoppedOrQuit, actualSeconds == nil, startedAt != nil else {
            return false
        }
        return (endedAt ?? session.endedAt) == session.endedAt
    }

    /// The seconds from its first start to when it was last left, or its
    /// session ended; none for a step never entered.
    var secondsSpent: TimeInterval {
        guard let start = startedAt, let end = endedAt ?? session.endedAt, end > start else {
            return 0
        }
        return end.timeIntervalSince(start)
    }

    /// Whether the step plays the song its session works on: the song,
    /// in any of its steps, or eyes closed.
    public var playsTheSessionsSong: Bool { kind.playsTheSessionsSong }

    /// The song it played: a review's own, or its session's for a step
    /// that plays that; nil for any other.
    public var song: SongID? { playedSong?.songID }

    /// The record of the song it played (``song``).
    var playedSong: SongRecord? {
        if step == .review { return reviewedSong }
        return kind.playsTheSessionsSongWhenItHasOne ? session.song : nil
    }

    /// The part of the song it worked on, as the part is now; nil for the
    /// whole song, or a step on no song.
    public var part: SongSection? { itemSection?.section }

    /// What it worked on, as a goal names it: its part, or its song, a
    /// scale or a chord change; nil for a step on no one item.
    public var item: PracticeItem? {
        if let part = itemSection { return .section(id: part.sectionID) }
        switch kind {
        case .scale: return itemID.map { .scale(id: $0) }
        case .chordChanges: return itemID.map { .change(id: $0) }
        default: return song.map(PracticeItem.song)
        }
    }
}

extension StepKind {
    /// Whether a step of this kind plays its session's song, when the
    /// session has one: hearing it, playing it, or eyes closed.
    fileprivate var playsTheSessionsSongWhenItHasOne: Bool {
        self == .hearIt || self == .song || self == .eyesClosed
    }
}

extension PracticeSession {
    /// The tempo its song was last played at in it, in BPM: what its
    /// rating was of. In the song's own step, not with eyes closed, which
    /// is often played slower and isn't where the tempo climbs; eyes
    /// closed only when no other step has one. Nil without a song, or
    /// with no rep of it at a known tempo.
    public var songTempoBPM: Int? {
        guard song != nil else { return nil }
        let playing = orderedSteps.filter(\.playsTheSessionsSong)
        return Self.lastTempo(in: playing.filter { $0.kind != .eyesClosed })
            ?? Self.lastTempo(in: playing)
    }

    /// The tempo of the last rep in `steps` that has one.
    private static func lastTempo(in steps: [SessionStep]) -> Int? {
        steps.flatMap(\.orderedReps).filter { $0.tempoBPM != nil }
            .max { $0.playedAt < $1.playedAt }?.tempoBPM
    }
}
