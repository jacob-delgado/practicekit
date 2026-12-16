import Foundation
import PracticeVocabulary
import SwiftData

/// One guided practice session: what was planned, when it ran, how it
/// ended and how it felt. Totals (time, streaks) are computed from its
/// steps and reps.
@Model
public final class PracticeSession {
    #Index<PracticeSession>([\.person, \.startedAt])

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
    public var id = UUID()
    /// Who practiced, one way.
    public var person: Person
    /// The minutes the person said they would practice.
    public var plannedMinutes = 0
    /// The song worked on, one way.
    var song: SongRecord?
    /// When the session started.
    public var startedAt = Date.now
    /// When it ended; nil while it runs.
    public var endedAt: Date?
    /// How it ended, as an ``Ending`` raw value: set exactly when
    /// ``endedAt`` is.
    public var endingValue: String?
    /// Seconds spent paused.
    public var pausedSeconds = 0.0
    /// How it felt, as a ``Feeling`` raw value.
    public var feelingValue: String?
    /// The person's note.
    public var note = ""
    /// Its steps, in order.
    @Relationship(deleteRule: .cascade, inverse: \SessionStep.session)
    public var steps: [SessionStep]? = []
    /// Each time the coach offered help in it.
    @Relationship(deleteRule: .cascade, inverse: \HelpShown.session)
    var helpShown: [HelpShown]? = []
    /// Each suggestion taken in it.
    @Relationship(deleteRule: .cascade, inverse: \HelpTaken.session)
    var helpTaken: [HelpTaken]? = []

    /// A session for `person` of `plannedMinutes` on `song`.
    init(person: Person, plannedMinutes: Int, song: SongRecord?, startedAt: Date) {
        self.person = person
        self.plannedMinutes = plannedMinutes
        self.song = song
        self.startedAt = startedAt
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
    public var feeling: Feeling? {
        get { feelingValue.flatMap(Feeling.init) }
        set { feelingValue = newValue?.rawValue }
    }

    /// The steps in their order.
    public var orderedSteps: [SessionStep] {
        (steps ?? []).sorted { $0.order < $1.order }
    }

    /// Seconds practiced, without pauses, once finished.
    public var practicedSeconds: Double? {
        endedAt.map { max(0, $0.timeIntervalSince(startedAt) - pausedSeconds) }
    }
}

/// One step of a session and what happened in it.
@Model
public final class SessionStep {
    /// The identity.
    public var id = UUID()
    /// The session it belongs to.
    public var session: PracticeSession?
    /// Its place in the session, from 0.
    public var order = 0
    /// What it is, as a `StepKind` raw value.
    public var kind = ""
    /// The minutes planned for it.
    public var plannedMinutes = 0
    /// When it was first started, if it was.
    public var startedAt: Date?
    /// When it was last left.
    public var endedAt: Date?
    /// Every rep played in it.
    @Relationship(deleteRule: .cascade, inverse: \RepRecord.step)
    public var reps: [RepRecord]? = []

    /// Step `order` of `kind` with `plannedMinutes`.
    public init(order: Int, kind: String, plannedMinutes: Int) {
        self.order = order
        self.kind = kind
        self.plannedMinutes = plannedMinutes
    }

    /// The reps in the order they were played.
    public var orderedReps: [RepRecord] {
        (reps ?? []).sorted { $0.playedAt < $1.playedAt }
    }
}

extension SessionStep {
    /// Whether the person reached it: entered, or with reps. Planned
    /// isn't practiced.
    var wasReached: Bool { startedAt != nil || !orderedReps.isEmpty }

    /// The seconds from its first start to when it was last left, or its
    /// session ended; none for a step never entered.
    var secondsSpent: TimeInterval {
        guard let start = startedAt, let end = endedAt ?? session?.endedAt, end > start else {
            return 0
        }
        return end.timeIntervalSince(start)
    }

    /// Whether the step plays the song its session works on: the song,
    /// eyes closed, or a short session's one item when it has a song.
    public var playsTheSessionsSong: Bool {
        switch kind {
        case "song", "eyesClosed": true
        case "oneItem": session?.song != nil
        default: false
        }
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
        return Self.lastTempo(in: playing.filter { $0.kind != "eyesClosed" })
            ?? Self.lastTempo(in: playing)
    }

    /// The tempo of the last rep in `steps` that has one.
    private static func lastTempo(in steps: [SessionStep]) -> Int? {
        steps.flatMap(\.orderedReps).filter { $0.tempoBPM != nil }
            .max { $0.playedAt < $1.playedAt }?.tempoBPM
    }
}

/// One try at an item: clean or not, and whether it was the cold run.
@Model
public final class RepRecord {
    /// The identity.
    public var id = UUID()
    /// The step it was played in.
    public var step: SessionStep?
    /// Whether it was clean.
    public var isClean = false
    /// Whether it was the first, unwarmed try.
    public var isColdRun = false
    /// The tempo it was played at, if known.
    public var tempoBPM: Int?
    /// When it was played.
    public var playedAt = Date.now

    /// A rep played at `playedAt`.
    public init(isClean: Bool, isColdRun: Bool, tempoBPM: Int?, playedAt: Date) {
        self.isClean = isClean
        self.isColdRun = isColdRun
        self.tempoBPM = tempoBPM
        self.playedAt = playedAt
    }
}
