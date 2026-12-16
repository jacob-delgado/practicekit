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

    /// A session for `person` on `song`.
    init(person: Person, song: SongRecord?, startedAt: Date) {
        self.person = person
        self.song = song
        self.startedAt = startedAt
    }

    /// The minutes the person said they would practice: their steps'.
    public var plannedMinutes: Int { (steps ?? []).map(\.plannedMinutes).reduce(0, +) }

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

/// One step of a session and what happened in it: the step of the method
/// it played, what it worked on, and its reps.
@Model
public final class SessionStep {
    /// The identity.
    public var id = UUID()
    /// The session it belongs to.
    public var session: PracticeSession
    /// Its place in the session, from 0.
    public var order = 0
    /// The step of the method it played, as a ``MethodStep`` raw value.
    public var stepValue = MethodStep.song.rawValue
    /// The minutes planned for it.
    public var plannedMinutes = 0
    /// When it was first started, if it was.
    public var startedAt: Date?
    /// When it was last left.
    public var endedAt: Date?
    /// The seconds it took with the pauses left out, kept as its session
    /// ends: what Progress counts as early, on time or over. Nil while
    /// the session runs, and for a step never entered or cut short,
    /// which isn't paced.
    public var actualSeconds: Double?
    /// The identity of the part of the song it worked on; nil for the
    /// whole song, or a step on no song.
    public var itemSectionID: String?
    /// That part's name as it was then: "Chorus".
    public var itemSectionName: String?
    /// The scale, chord change or warm-up exercise it worked on, by its
    /// id in Practice's catalogs.
    public var itemID: String?
    /// The song a review step played, one way.
    var reviewedSong: SongRecord?
    /// Every rep played in it.
    @Relationship(deleteRule: .cascade, inverse: \RepRecord.step)
    public var reps: [RepRecord]? = []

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
    public var playsTheSessionsSong: Bool { kind == .song || kind == .eyesClosed }

    /// The song it played: a review's own, or its session's for a step
    /// that plays that; nil for any other.
    public var song: SongID? {
        if step == .review { return reviewedSong?.songID }
        return kind.playsTheSessionsSongWhenItHasOne ? session.songID : nil
    }

    /// What it worked on, as a goal names it: its part, or its song, a
    /// scale or a chord change; nil for a step on no one item.
    public var item: PracticeItem? {
        if let id = itemSectionID { return .section(id: id) }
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
