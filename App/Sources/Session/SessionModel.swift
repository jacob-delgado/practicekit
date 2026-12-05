import AppKit
import Foundation
import Journal
import Library
import Observation
import Practice

/// A guided session as it runs: the steps, the coach for each, the clock,
/// and the journal records they write to.
@MainActor
@Observable
final class SessionModel {
    struct Help: Equatable {
        let title: String
        let suggestions: [Suggestion]
    }

    /// A piece of help: what it says, and what the player can do about it
    /// when the person takes it (#50).
    struct Suggestion: Hashable {
        /// What the player does.
        enum Action: Hashable {
            /// Slow the song down this many beats per minute.
            case slowDown(bpm: Int)
            /// Loop two bars around the trouble.
            case smallerLoop
        }

        let text: String
        var action: Action?
    }

    let record: PracticeSession
    let kinds: [StepKind]
    private(set) var index = 0
    private(set) var coaches: [RepCoach]
    private(set) var clock: SessionClock
    private(set) var secondsInStep: [Double]
    private(set) var now: Date
    /// The help showing. Each time it appears, why is recorded
    /// (docs/design.md, *Coach per step*).
    private(set) var help: Help? {
        didSet {
            guard let help, help.title != oldValue?.title, let person = record.person else {
                return
            }
            try? journal.recordHelpShown(help.title, in: record, for: person, at: .now)
        }
    }
    /// Today's goals met and set, for the summary; nil on a day with none.
    var goalsToday: (met: Int, total: Int)? {
        guard let person = record.person,
            let goals = try? journal.goals(for: person, on: record.startedAt), !goals.isEmpty
        else { return nil }
        return (goals.filter(\.isDone).count, goals.count)
    }

    /// The suggestions of the help showing that the person chose to try.
    private(set) var taken: Set<String> = []
    private var enteredStepAt: Date
    private var chimed: Set<Int> = []
    private let journal: Journal
    private let rules: PracticeRules
    /// The scale step's scale and gate, when the plan has a scale step.
    let scales: ScaleModel?
    @ObservationIgnored private var chordSteps: [Song.ID: ChordStepModel] = [:]
    @ObservationIgnored private let wakeLock = WakeLock(reason: "Practicing a guided session")
    /// Focus: the current step fills the window, with the step list at the side.
    var isFocused = false

    init(
        journal: Journal, person: Person, minutes: Int, songPath: String?, plan: [PlannedStep],
        rules: PracticeRules, at date: Date = .now
    ) throws {
        self.journal = journal
        self.rules = rules
        record = try journal.startSession(
            for: person, plannedMinutes: minutes, songPath: songPath,
            steps: plan.map { ($0.kind.rawValue, $0.minutes) }, at: date)
        kinds = plan.map(\.kind)
        coaches = plan.map { RepCoach(rules: rules, startsWithColdRun: $0.kind.startsWithColdRun) }
        clock = SessionClock(startedAt: date)
        secondsInStep = Array(repeating: 0, count: plan.count)
        now = date
        enteredStepAt = date
        scales =
            plan.contains { $0.kind == .scale }
            ? ScaleModel(journal: journal, person: person, on: date) : nil
        if let first = record.orderedSteps.first { try? journal.enter(first, at: date) }
        wakeLock.hold(true)
    }

    var step: StepKind { kinds[index] }
    var coach: RepCoach { coaches[index] }
    var canGoBack: Bool { index > 0 }
    var canGoForward: Bool { index < kinds.count - 1 }

    /// Seconds practiced in the whole session.
    var elapsed: Double { clock.elapsed(at: now) }

    /// Seconds left in the current step's plan (negative when over).
    var stepRemaining: Double {
        let planned = Double(record.orderedSteps[index].plannedMinutes) * Self.secondsPerMinute
        return planned - stepSeconds(index)
    }

    func stepSeconds(_ step: Int) -> Double {
        secondsInStep[step]
            + (step == index && clock.state == .running ? now.timeIntervalSince(enteredStepAt) : 0)
    }

    /// The chord changes step for `song`, made once per song; nil without a
    /// person to record for.
    func chords(for song: Song) -> ChordStepModel? {
        if let existing = chordSteps[song.id] { return existing }
        guard let person = record.person else { return nil }
        let model = ChordStepModel(
            journal: journal, person: person, song: song, silent: Self.isSilent)
        chordSteps[song.id] = model
        return model
    }

    /// Seconds in a planned minute: 60, or fewer under UI test
    /// (`PRACTICEKIT_UI_TEST_MINUTE`) so a test can see a step run over.
    static var secondsPerMinute: Double {
        #if DEBUG
            if let seconds = ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_MINUTE"]
                .flatMap(Double.init)
            {
                return seconds
            }
        #endif
        return 60
    }

    /// UI tests play no sound.
    private static var isSilent: Bool {
        #if DEBUG
            UITestLibrary.isActive
        #else
            false
        #endif
    }

    /// Advances the clocks to `date`, chiming once when a step's time is up.
    func tick(_ date: Date = .now) {
        now = date
        if stepRemaining <= 0, !chimed.contains(index), clock.state == .running {
            chimed.insert(index)
            if AppSettings.playsStepChime { NSSound(named: "Glass")?.play() }
        }
    }

    /// The session's song as it plays, in beats per minute (its tempo at
    /// the player's speed); nil when it isn't the song showing. Kept with
    /// each rep, for best clean tempo.
    var songTempoBPM: Int?

    /// The session's song, by its path in the library.
    var songPath: String? { record.songPath }

    /// Records a rep in the current step.
    func record(_ rep: Rep) {
        guard step.countsReps, clock.state == .running else { return }
        let wasCold = coaches[index].awaitsColdRun
        coaches[index].record(rep)
        try? journal.recordRep(
            clean: rep == .clean, coldRun: wasCold, tempoBPM: songTempoBPM,
            in: record.orderedSteps[index], at: .now)
        if coaches[index].needsHelp {
            help = Help(title: "Three misses in a row", suggestions: struggling)
        }
    }

    /// The person asked for help.
    func askForHelp(_ reason: String) {
        switch reason {
        case "tense":
            help = Help(
                title: "Feeling tense",
                suggestions: [
                    "Use the least pressure that still rings.",
                    "Drop your shoulders and shake your hands out.",
                    "Slow down.", "Sharp pain, numbness or an aching wrist: stop for today.",
                ].map { Suggestion(text: $0) })
        default:
            help = Help(
                title: "Stuck",
                suggestions: struggling + [
                    Suggestion(text: "Find what breaks before the next try.")
                ])
        }
    }

    func dismissHelp() {
        coaches[index].tookHelp()
        help = nil
        taken = []
    }

    /// Records that the person is trying `suggestion` (docs/design.md:
    /// every suggestion taken is recorded).
    func take(_ suggestion: Suggestion) {
        guard let person = record.person, !taken.contains(suggestion.text) else { return }
        try? journal.recordHelpTaken(suggestion.text, in: record, for: person, at: .now)
        taken.insert(suggestion.text)
    }

    /// Whether the session is on one of the person's lesson days.
    var isLessonDay: Bool {
        guard let person = record.person else { return false }
        return (try? journal.lesson(on: record.startedAt, for: person)) != nil
    }

    func go(to step: Int) {
        guard kinds.indices.contains(step), step != index else { return }
        leaveStep()
        index = step
        help = nil
        enteredStepAt = now
        try? journal.enter(record.orderedSteps[step], at: now)
    }

    func next() { go(to: index + 1) }
    func previous() { go(to: index - 1) }

    /// Whether the session has ended; the summary is showing.
    var isEnded: Bool { clock.isEnded }

    func togglePause() {
        guard !clock.isEnded else { return }
        if clock.isPaused {
            clock.resume(at: .now)
            enteredStepAt = .now
        } else {
            secondsInStep[index] += Date.now.timeIntervalSince(enteredStepAt)
            clock.pause(at: .now)
        }
        wakeLock.hold(!clock.isPaused)
        now = .now
    }

    /// Ends the session; the summary asks how it felt.
    func finish() {
        guard !clock.isEnded else { return }
        now = .now
        leaveStep()
        clock.end(at: now)
        // One save: how it ended, the time paused, and each step's time.
        try? journal.end(
            record, as: .finished, at: now, pausedSeconds: clock.paused(at: now),
            stepSeconds: secondsInStep)
        wakeLock.hold(false)
    }

    /// Saves how the session felt, and how its song and (on a lesson day)
    /// the lesson felt.
    func save(
        feeling: PracticeSession.Feeling?, note: String, song: PracticeSession.Feeling? = nil,
        lesson: PracticeSession.Feeling? = nil
    ) {
        try? journal.rate(record, feeling: feeling, note: note)
        guard let person = record.person else { return }
        if let song, let path = record.songPath {
            try? journal.rate(song: path, in: record, for: person, feeling: song)
        }
        if let lesson {
            try? journal.rateLesson(on: record.startedAt, for: person, feeling: lesson, note: "")
        }
    }

    /// The cold run of the first step that has one.
    var coldRun: Rep? { coaches.compactMap(\.coldRun).first }
    var bestStreak: Int { coaches.map(\.bestStreak).max() ?? 0 }

    private func leaveStep() {
        if clock.state == .running { secondsInStep[index] += now.timeIntervalSince(enteredStepAt) }
        try? journal.leave(record.orderedSteps[index], at: now)
    }

    /// The help for misses in a row, from the method's numbers.
    private var struggling: [Suggestion] {
        [
            Suggestion(
                text: "Slow down \(rules.tempoDown) BPM.", action: .slowDown(bpm: rules.tempoDown)),
            Suggestion(
                text: "Make the loop smaller: two bars around the change.", action: .smallerLoop),
            Suggestion(text: "Hear it first, then try again."),
        ]
    }
}
