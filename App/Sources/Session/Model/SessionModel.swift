import AppKit
import Foundation
import Journal
import Library
import Observation
import Practice
import SongTempo

/// A guided session as it runs: the steps, the coach for each, the clock,
/// and the journal records they write to.
@MainActor
@Observable
final class SessionModel {
    /// The help showing: why, what it suggests, and what the person chose
    /// to try.
    struct Help: Equatable {
        let reason: HelpReason
        let suggestions: [Suggestion]
        let taken: Set<Suggestion>

        var title: String { reason.title }
    }

    let record: PracticeSession
    let kinds: [StepKind]
    /// What each step works on, in words, where it says more than its
    /// kind; the scale step's and the chord changes', as last chosen in it.
    private(set) var details: [String?]
    /// The changes each chord changes step was chosen again to drill, by
    /// its place.
    private(set) var changesChosen: [Int: Drill.ChangeChoice] = [:]
    /// Whether Choose Changes is open over the chord changes step.
    var isChoosingChanges = false
    /// What each long day's step on the part missed most found to work
    /// on, by its place (SessionModel+PartMissedMost.swift).
    var partsFound: [Int: PartFound] = [:]
    /// Today's misses in each of the song's parts, by the part's identity,
    /// as each such step read them.
    var missesFound: [Int: [String: Int]] = [:]
    /// Whether Choose Part is open over such a step.
    var isChoosingPart = false
    /// The steps whose cold run was set up to count as they started.
    var coldRunsSetUp: Set<Int> = []
    /// Whether the step's song is still to be set to its left-off tempo.
    @ObservationIgnored var leftOffSetUp = LeftOffSetUp.due
    /// The song's name as the library shows it, or its folder's when the
    /// library has it no more; nil without a song.
    let songName: String?
    /// The session as it runs: its state, steps, time and coaches
    /// (Practice's ``SessionRun``).
    private(set) var run: SessionRun
    /// The moment the views show the session at, advanced each second.
    private(set) var now: Date
    /// Today's goals met and set, for the summary; nil on a day with none.
    /// Read as the summary draws, so goals ticked off as the session ended
    /// count.
    var goalsToday: (met: Int, total: Int)? {
        guard let person = record.person else { return nil }
        // Read while the summary draws, where saying a problem would change
        // state mid-draw; the line is left out, and the session's own saves
        // say when the journal fails.
        // swiftlint:disable:next no_silent_try
        guard let goals = try? journal.goals(for: person, on: record.startedAt), !goals.isEmpty
        else { return nil }
        return (goals.filter(\.isDone).count, goals.count)
    }
    /// Whether the session's first run is the day's cold run, for the
    /// summary to name it.
    private(set) var startsWithDaysColdRun = true
    /// The ended session's longest clean run, for the summary.
    private(set) var longestCleanRun: CleanRun?

    /// The method's numbers the session coaches by.
    let rules: PracticeRules
    let journal: Journal
    let problems: LibraryProblems
    /// Song tempos corrected, which the runs the session keeps (its first
    /// runs, a rep saved on Try Again) move with.
    let corrector: TempoCorrector
    /// The scale step's scale and gate, when the plan has a scale step.
    let scales: ScaleModel?
    /// A long day's last scale step: the scale the day worked on,
    /// recalled; made as the step is first entered, once that is known.
    private(set) var scalesFromMemory: ScaleModel?
    /// Each chord changes step's model, by the song's path or the pair's
    /// change.
    @ObservationIgnored private var chordSteps: [String: ChordStepModel] = [:]
    @ObservationIgnored private let wakeLock = WakeLock(reason: "Practicing a guided session")
    /// What each step reviews, by its place: what a review step plays in
    /// turn (``PlanTargets/reviewTargets(of:)``), nil for any other step.
    let reviews: [ReviewTarget?]
    /// The song's practice before this session, read as it starts: how
    /// far it is past full speed.
    private(set) var songBefore = SongPracticed()
    /// Each review's song's practice before this session, by its path:
    /// where a play-through was left off, where its last run slipped, and
    /// how its earlier reviews ended.
    private(set) var reviewSongsBefore: [String: SongPracticed] = [:]
    /// When the review's question showing appeared; nil while none is.
    @ObservationIgnored var questionAskedAt: Date?
    /// How many times a question has started taking answers, so what
    /// reads whether it takes them looks again.
    var answersOpened = 0
    /// Focus: the current step fills the window, with the step list at the side.
    var isFocused = false

    init(
        journal: Journal, problems: LibraryProblems, corrector: TempoCorrector, person: Person,
        plan: ApprovedPlan, songPath: String?, songName: String?, details: [String?],
        targets: PlanTargets, rules: PracticeRules, playableSongPaths: Set<String>,
        at date: Date = .now
    ) throws {
        self.journal = journal
        self.problems = problems
        self.corrector = corrector
        self.playableSongPaths = playableSongPaths
        let items = targets.items(of: plan.steps.map(\.step))
        var planned: [SessionStep.Plan] = []
        for (index, (step, detail)) in zip(plan.steps, details).enumerated() {
            planned.append(
                SessionStep.Plan(
                    kind: step.kind.rawValue, minutes: step.minutes, title: detail,
                    item: items[index]))
        }
        record = try journal.startSession(
            for: person, plannedMinutes: plan.totalMinutes, songPath: songPath, steps: planned,
            at: date)
        reviews = targets.reviewTargets(of: plan.steps.map(\.step))
        kinds = plan.steps.map(\.kind)
        self.details = details
        self.songName = songName ?? songPath.map { URL(filePath: $0).lastPathComponent }
        self.rules = rules
        run = SessionRun(plan: plan, rules: rules, at: date, minuteLength: Self.secondsPerMinute)
        now = date
        scales = plan.steps.lazy.compactMap(\.step.scaleChoice).first.map {
            ScaleModel(journal: journal, person: person, choice: $0, rules: rules, on: date)
        }
        if let first = record.orderedSteps.first {
            problems.attempt(.notSaved("the start of the first step")) {
                try journal.enter(first, at: date)
            }
        }
        if let songPath {
            problems.attempt(.notRead("whether today's cold run is played")) { [self] in
                // A later sitting plays the song warm: its first run is a rep.
                let played = try journal.hasPlayedColdRun(
                    ofSong: songPath, for: person, onDayOf: date)
                if played { run.coldRunPlayedEarlier() }
                startsWithDaysColdRun = !played
            }
        }
        readSongBefore()
        wakeLock.hold(true)
    }

    /// What a move the run refused needs: nothing. The run refuses one it
    /// isn't in a state for, such as a key pressed as the session ended,
    /// or Pause while Stop awaits an answer, and the session stays as it is.
    /// A run through marked without saying what it played is the
    /// session's mistake, not the person's: caught in a debug build.
    static func nothingToDo(_ error: SessionRun.Failure) {
        switch error {
        case .notRunning, .notPaused, .notUnderway, .notAskingToStop, .ended, .noSuchStep,
            .notLastStep, .noReps, .asking, .noRunThrough, .notAsked, .takesNoPart:
            break
        case .runThroughUnsaid:
            assertionFailure("A run through was marked without what it played")
        }
    }

    /// The library's songs that can play, by path: those at the start, kept
    /// current by the window on every screen, so a song whose files go
    /// mid-session stops taking runs, from a pedal on any screen too.
    var playableSongPaths: Set<String>
    /// Songs the player couldn't open, by path: tracks that can't be read,
    /// or sound that won't start.
    private var failedSongPaths: Set<String> = []
    /// Songs played with the click in place of their tracks, gone from
    /// the library, by path (SessionModel+Click.swift).
    var clickInstead: [String: ClickInstead] = [:]
    /// Whether the step plays a song that can't play now: its separated
    /// tracks are gone, the player couldn't open it, or the song is gone;
    /// unless it is played with the click instead.
    var stepSongCantPlay: Bool {
        guard !stepPlaysWithClick else { return false }
        return stepSong.map {
            !playableSongPaths.contains($0.path) || failedSongPaths.contains($0.path)
        } ?? false
    }
    /// The song the step plays: a song step's, or the song the review is
    /// of.
    var stepSong: SongFocus? { song(ofStep: run.index) }
    /// The chord changes step for `source`, made once each; nil without a
    /// person to record for.
    func chords(for source: ChordStepModel.Source) -> ChordStepModel? {
        let key =
            switch source {
            case .song(let song): Self.chordStepKey(.fromSong, songPath: song.relativePath)
            case .pair(let change): Self.chordStepKey(.pair(change), songPath: nil)
            }
        if let existing = chordSteps[key] { return existing }
        guard let person = record.person else { return nil }
        let model = ChordStepModel(
            journal: journal, problems: problems, person: person, source: source,
            silent: Self.isSilent)
        model.followYourCapo(capoOnYourGuitar ?? 0)
        chordSteps[key] = model
        return model
    }

    /// Where `chordSteps` keeps the step drilling `choice`: by the song's
    /// path (`songPath`) or the pair's change.
    private static func chordStepKey(_ choice: Drill.ChangeChoice, songPath: String?) -> String {
        switch choice {
        case .fromSong: songPath ?? ""
        case .pair(let change): "→" + change.id
        }
    }

    /// Holds each chord minute, and the scale review's, while the session
    /// isn't running, and runs it on once it is again.
    private func holdMinutes(at date: Date) {
        for chords in chordSteps.values {
            if run.isRunning { chords.resume(at: date) } else { chords.hold(at: date) }
        }
        for scales in [scales, scalesFromMemory].compactMap(\.self) {
            if run.isRunning { scales.resume(at: date) } else { scales.hold(at: date) }
        }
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
        for chords in chordSteps.values { chords.tick(date) }
        scales?.tick(date)
        scalesFromMemory?.tick(date)
        // The run changes only when the chime is due, so the session's
        // views (and the song's player) aren't redrawn every second.
        guard run.isChimeDue(at: date) else { return }
        _ = run.tick(at: date)
        if AppSettings.playsStepChime { NSSound(named: "Glass")?.play() }
    }

    /// How the session's song plays: its tempo at the player's speed, its
    /// own (full speed), and whether its guitar part is silent; no tempo,
    /// and the guitar heard, when it isn't the song showing. A rep of a
    /// step that plays the song keeps the slowest tempo played since the
    /// last, and the guitar off only if it was off all along
    /// (``played(forRun:)``), or these with nothing played, for best clean
    /// tempo and the cold run with the guitar off; its full
    /// speed is what the coach says a run's tempo against, and sizes its
    /// help's slowing down by. A plain loop
    /// saved as a section takes the step's runs over it along.
    var songPlaying = HowPlayed() {
        didSet {
            if stepSong?.path == songPath, let fullSpeed = songPlaying.fullSpeedBPM {
                sessionSongFullSpeedBPM = fullSpeed
            }
            run.songPlays(atFullSpeed: songPlaying.fullSpeedBPM)
            carryRuns(from: oldValue.covering)
            if songPlaying.fullSpeedBPM != oldValue.fullSpeedBPM { fullSpeedShowingChanged() }
        }
    }
    /// The session's song's full speed, as last shown while a step played
    /// it: the cold run and Session Saved say tempos against it on any
    /// step, where ``songPlaying`` has the song showing now, another's in
    /// a review and none in a drill.
    private(set) var sessionSongFullSpeedBPM: Int?
    /// Whether a run was marked over a loop or a section: Session Saved
    /// then says the time on it counts, which a student who spent it on
    /// one lick doubts.
    private(set) var hasPlayedALoop = false
    /// How each step's first run was played, by step, once played; said
    /// at the tempo kept now (SessionModel+FirstRun.swift).
    var firstRuns: [Int: FirstRun] = [:]
    /// Where each step's pass leaves its tempo, by step, once it has
    /// passed over its own stretch at a known tempo
    /// (SessionModel+Ladder.swift).
    var ladders: [Int: PracticeProgress.TempoLadder] = [:]
    /// Each line's best tempo held on each day before the session's, read
    /// once, until a correction of the song's tempo moves them.
    @ObservationIgnored var earlierBestDays: [TempoLine: [PracticeProgress.TempoLadder.Day]] = [:]
    /// The player showing the step's song, which says what a run played
    /// on it covered; nil while it shows another song or none. A player
    /// newly handed over forgets what it played before: looping the
    /// chorus before the session, or in a step with no song, is none of
    /// this step's runs.
    @ObservationIgnored weak var runsPlayed: (any RunsPlayed)? {
        didSet { handedOver(from: oldValue) }
    }
    /// What the step's player showed as it closed, as the person went to
    /// another screen: a run marked there is taken as played so
    /// (SessionModel+Played.swift).
    @ObservationIgnored var stepShown: StepShown?
    /// The capo on the person's guitar, from the player showing the
    /// session's song in standard tuning; nil otherwise. The song's chord
    /// changes with no way chosen yet are shown behind it.
    var capoOnYourGuitar: Int? {
        didSet {
            guard capoOnYourGuitar != oldValue else { return }
            for chords in chordSteps.values { chords.followYourCapo(capoOnYourGuitar ?? 0) }
        }
    }
    /// The click's tempo while it runs; nil while it is stopped. Kept with
    /// each rep of any other step (a scale, a warm-up, chord changes).
    var clickBPM: Int?

    /// The session's song, by its path in the library.
    var songPath: String? { record.songPath }

    /// Notes what the player made of the song at `path`: one it couldn't
    /// read takes no runs, until it loads.
    func playerOpened(_ path: String, phase: PlayerModel.Phase) {
        switch phase {
        case .failed: failedSongPaths.insert(path)
        case .ready: failedSongPaths.remove(path)
        case .loading: break
        }
    }

    /// Records a rep in the current step; nothing while paused or ended,
    /// on a step that counts none, or on a song that can't play.
    private func mark(_ rep: Rep) {
        guard !stepSongCantPlay else { return }
        if markFromMemory(rep) { return }
        // Refused (paused, and pressed by a pedal, say), a run leaves what
        // was played since the last for the next to cover.
        guard run.canRecordRep else { return }
        let step = record.orderedSteps[run.index]
        let played = played(forRun: rep)
        let recorded: RepCoach.Recorded
        do {
            recorded = try run.record(
                rep, over: played.covering, runningThrough: runThroughPlaying)
        } catch {
            return Self.nothingToDo(error)
        }
        runsPlayed?.runMarked()
        if played.covering != .wholeSong { hasPlayedALoop = true }
        let tempo = run.step.kind.repTempo(songBPM: played.tempoBPM, clickBPM: clickBPM)
        let date = Date.now
        let songPath = run.step.kind.playsSong ? song(ofStep: run.index)?.path : nil
        problems.attempt(.notSaved("your rep")) { [journal, corrector] in
            // Saved on Try Again after a correction, even one saved by the
            // same Try Again a moment before, it moves as the reps saved
            // before the correction did.
            let saved = corrector.tempo(tempo, ofSong: songPath, playedAt: date)
            try journal.recordRep(
                clean: rep == .clean, coldRun: recorded.wasColdRun, tempoBPM: saved,
                guitar: played.guitar, keyShiftSemitones: played.keyShift.semitones,
                covering: played.coverage,
                over: played.covering.loop, in: step, at: date)
        }
        if run.step.kind == .scale { stepScales?.record(rep, tempoBPM: tempo, at: date) }
        // Only a step that plays the song has a first run.
        if recorded.wasFirstRun { noteFirstRun(played: played, at: tempo, on: date) }
        keepReviewRun(recorded.run)
        if recorded.broughtHelp { noteHelpShown() }
        if rep == .clean, run.coach.hasPassed { noteLadder() }
    }

    /// Keeps how the step's first run was played, at `tempo` on `date`,
    /// to compare the runs after it with.
    private func noteFirstRun(played: HowPlayed, at tempo: Int?, on date: Date) {
        firstRuns[run.index] = FirstRun(
            played: HowPlayed(
                tempoBPM: tempo, fullSpeedBPM: played.fullSpeedBPM, guitar: played.guitar,
                keyShift: played.keyShift, covering: played.covering, backing: played.backing),
            at: date)
    }

    /// The song plays over what it does now, where it played over
    /// `earlier`: when that was a plain loop since saved as a section, the
    /// step's last runs over it carry over, counted on as the section's,
    /// and every run over that loop of the song is marked as its in the
    /// journal, earlier days' too, so they're charted.
    private func carryRuns(from earlier: PlayedStretch) {
        let now = songPlaying.covering
        guard case .section(let id, let name, let loop) = now, now.isSaved(from: earlier),
            let song = song(ofStep: run.index)?.path, let person = record.person
        else { return }
        run.carryRuns(from: earlier, to: now)
        problems.attempt(.notSaved("your runs as \(name)'s")) { [journal] in
            try journal.markLoopRuns(
                over: loop, ofSong: song, for: person, asSection: id, named: name)
        }
    }
}

/// The session's time, as the views show it.
extension SessionModel {
    /// Why the session is paused, or nil while it runs.
    var pause: SessionRun.Pause? { run.pause }
    var isPaused: Bool { pause != nil }

    /// Seconds practiced in the whole session.
    var elapsed: Double { run.elapsed(at: now) }
    /// Whether it practiced less than the shortest session, so it wasn't
    /// one of the day's sittings.
    var isFalseStart: Bool { run.isFalseStart(at: now) }

    /// Seconds left in the current step's plan (negative when over).
    var stepRemaining: Double { run.remaining(at: now) }

    /// Seconds practiced in step `step`.
    func stepSeconds(_ step: Int) -> Double { run.seconds(inStep: step, at: now) }
}

/// Moving through the steps, and pausing.
extension SessionModel {
    /// Goes to step `step` now; nothing once the session has ended.
    func go(to step: Int) {
        let date = Date.now
        let from = run.index
        do { try run.go(to: step, at: date) } catch { return Self.nothingToDo(error) }
        guard from != run.index else { return }
        now = date
        leftOffSetUp = .due
        runsPlayed?.endTheRun()
        runsPlayed?.forgetPlayed()
        stepShown?.since = nil
        if ladders[run.index] == nil, run.coach.hasPassed { noteLadder() }
        recallTheScaleIfDue()
        findThePartMissedMostIfDue()
        setUpTheColdRunIfDue()
        // While paused, at the moment the pause began: no activity falls
        // inside a pause, should the session be ended at launch instead.
        let moment = run.standing(at: date)
        let left = record.orderedSteps[from]
        let entered = record.orderedSteps[step]
        problems.attempt(.notSaved("the move to another step")) { [journal] in
            try journal.leave(left, at: moment)
            try journal.enter(entered, at: moment)
        }
    }

    /// Makes the recall of the scale the day worked on, as a long day's
    /// last scale step is first entered.
    private func recallTheScaleIfDue() {
        guard case .scaleFromMemory = run.step.step, scalesFromMemory == nil,
            let step = scales?.step, let person = record.person
        else { return }
        scalesFromMemory = ScaleModel(
            journal: journal, person: person, recalling: step, rules: rules, on: now)
    }

    func next() { go(to: index + 1) }
    func previous() { go(to: index - 1) }

    /// Whether the session has ended; the summary is showing.
    var isEnded: Bool { run.isEnded }

    /// Pauses or resumes; nothing while Stop is asked or once ended. Each
    /// resume saves the time paused so far.
    func togglePause() {
        let date = Date.now
        let resuming = isPaused
        do {
            if resuming { try run.resume(at: date) } else { try run.pause(at: date) }
        } catch {
            return Self.nothingToDo(error)
        }
        holdMinutes(at: date)
        wakeLock.hold(run.isRunning)
        if resuming {
            let paused = run.paused(at: date)
            problems.attempt(.notSaved("the time paused", of: record.id)) { [journal, record] in
                try journal.savePaused(record, seconds: paused)
            }
        }
        now = date
    }
}

/// The scale step's scale, chosen again in the step.
extension SessionModel {
    /// Whether the Session menu's Choose Scale… opens: on the scale step,
    /// running, while it can choose.
    var canChooseScale: Bool {
        run.step.kind == .scale && !isPaused && !isEnded && stepScales?.canChoose == true
    }

    /// Works on `choice` in the scale step for the rest of the session,
    /// and keeps it as what the step was, for the report.
    func chooseScale(_ choice: Drill.ScaleChoice) {
        guard let scales, run.step.kind == .scale else { return }
        scales.choose(choice)
        // Unread, the step says so and the journal keeps what it was.
        if case .failed = scales.mode { return }
        keep(scales.step?.title ?? ScalePath.title, item: scales.step?.id, as: "the scale chosen")
    }

    /// Works on `focus` in a long day's step on the part missed most, and
    /// keeps it as what the step was, for the report; whether it could, as
    /// it can't while Stop is asked.
    @discardableResult
    func workOn(_ focus: SongFocus) -> Bool {
        do { try run.workOn(focus) } catch {
            Self.nothingToDo(error)
            return false
        }
        let song = songName ?? URL(filePath: focus.path).lastPathComponent
        keep(focus.part.map { "\(song), \($0.name)" } ?? song, item: focus.part?.id, as: "the part")
        return true
    }

    /// Keeps `title`, `item` by identity, as what the step on now works
    /// on, in its list and for the report, saying `what` wasn't saved
    /// should it not be.
    private func keep(_ title: String, item: String?, as what: String) {
        details[run.index] = title
        problems.attempt(.notSaved(what)) { [journal, record, index = run.index] in
            try journal.change(stepAt: index, of: record, to: title, item: item)
        }
    }
}

/// The chord changes step's changes, chosen again in the step.
extension SessionModel {
    /// Whether Choose Changes… opens: on a chord changes step, running,
    /// with someone practicing to keep its minutes for.
    var canChooseChanges: Bool {
        guard case .drill(.changes) = run.step.step else { return false }
        return !isPaused && !isEnded && record.person != nil
    }

    /// Drills `choice` in the chord changes step for the rest of the
    /// session, and keeps it as what the step was, for the report.
    func chooseChanges(_ choice: Drill.ChangeChoice) {
        guard case .drill(.changes(let before)) = practiceStep, choice != before else { return }
        // A minute under way on the changes before is left, uncounted.
        chordSteps[Self.chordStepKey(before, songPath: songPath)]?.stopDrill()
        changesChosen[run.index] = choice
        let step = PracticeStep.drill(.changes(choice))
        guard let title = step.detail(pathScale: nil, review: nil, on: now, songs: []) else {
            details[run.index] = nil
            return
        }
        keep(title, item: step.item(pathScale: nil, review: nil), as: "the changes chosen")
    }
}

/// The step on now, as the session's views read it.
extension SessionModel {
    var index: Int { run.index }
    /// The tempo this step is played to the click at, if any, while the
    /// session is underway.
    var clickTempo: Int? {
        guard !isEnded else { return nil }
        // The scale step clicks at the tempo of the gate part being played.
        if run.step.kind == .scale, let tempo = stepScales?.clickTempo { return tempo }
        if let click = stepClickInstead { return click.bpm }
        return run.step.step.clickTempo(on: record.startedAt)
    }
    var step: StepKind { run.step.kind }
    /// The step on now, with what it works on.
    var practiceStep: PracticeStep {
        changesChosen[run.index].map { .drill(.changes($0)) } ?? run.step.step
    }
    var coach: RepCoach { run.coach }
    var canGoBack: Bool { run.canGoBack }
    var canGoForward: Bool { run.canGoForward }
    /// Whether a rep can be counted now: running, on a step that counts
    /// them, whose song can play.
    var canRecordRep: Bool { run.canRecordRep && !stepSongCantPlay }

}

/// Help: offered, asked for, taken and put away, each recorded.
extension SessionModel {
    /// The help showing, if any.
    var help: Help? {
        guard case .offered(let reason, let suggestions, let taken) = run.coach.help else {
            return nil
        }
        return Help(reason: reason, suggestions: suggestions, taken: taken)
    }

    /// The person asked for help.
    func askForHelp(_ reason: HelpReason) {
        do { try run.askForHelp(reason) } catch { return Self.nothingToDo(error) }
        noteHelpShown()
    }

    func dismissHelp() {
        run.dismissHelp()
    }

    /// Records that the person is trying `suggestion` (docs/design.md:
    /// every suggestion taken is recorded).
    func take(_ suggestion: Suggestion) {
        guard let person = record.person else { return }
        do {
            try run.take(suggestion)
        } catch {
            // The help has gone (put away, or the session ended) or never
            // offered it: there is nothing to take.
            return
        }
        let date = Date.now
        problems.attempt(.notSaved("the help you tried")) { [journal, record] in
            try journal.recordHelpTaken(suggestion.text, in: record, for: person, at: date)
        }
    }

    /// Each time help appears, why is recorded (docs/design.md, *Coach per
    /// step*).
    private func noteHelpShown() {
        guard let help, let person = record.person else { return }
        let date = Date.now
        problems.attempt(.notSaved("why help was offered")) { [journal, record] in
            try journal.recordHelpShown(help.title, in: record, for: person, at: date)
        }
    }
}

/// Stopping, finishing and saving how it went.
extension SessionModel {
    /// Whether Stop was asked and awaits an answer.
    var isAskingToStop: Bool {
        if case .askingToStop = run.state { true } else { false }
    }

    /// How the session ended, once it has.
    var ending: SessionRun.Ending? {
        if case .ended(let ending, _) = run.state { ending } else { nil }
    }

    /// Whether this is the last step, where the session finishes and saves.
    var isOnLastStep: Bool { run.isOnLastStep }

    /// Asks to stop: time stands still until the person answers.
    func askToStop() {
        let date = Date.now
        do { try run.askToStop(at: date) } catch { return Self.nothingToDo(error) }
        holdMinutes(at: date)
        now = date
    }

    /// Keeps practicing, as it was before Stop was asked.
    func cancelStop() {
        let date = Date.now
        do { try run.cancelStop(at: date) } catch { return Self.nothingToDo(error) }
        wakeLock.hold(run.isRunning)
        holdMinutes(at: date)
        now = date
        // A part found as Stop was asked waits for practice to go on.
        findThePartMissedMostIfDue()
    }

    /// Stops as of the moment Stop was asked; what was practiced is kept.
    func stop() {
        do { try run.stop() } catch { return Self.nothingToDo(error) }
        end(at: .now)
    }

    /// Ends the session because the app, the window or the person is going
    /// away; what was practiced is kept.
    func interrupt() {
        let date = Date.now
        do { try run.interrupt(at: date) } catch { return Self.nothingToDo(error) }
        end(at: date)
    }

    /// The Mac is going to sleep: time asleep isn't practice, so the session
    /// pauses, saying why, until the person resumes it.
    func macWillSleep() {
        let date = Date.now
        do { try run.pause(.macSlept, at: date) } catch { return Self.nothingToDo(error) }
        holdMinutes(at: date)
        wakeLock.hold(false)
        now = date
    }

    /// Finishes on the last step and saves; the summary asks how it felt.
    func finish() {
        let date = Date.now
        do { try run.finish(at: date) } catch { return Self.nothingToDo(error) }
        end(at: date)
    }

    /// Writes the ended run to the journal: the step left, how it ended, the
    /// time paused and each paced step's time, in one save.
    private func end(at date: Date) {
        guard case .ended(let ending, let endedAt) = run.state else { return }
        now = date
        let left = record.orderedSteps[run.index]
        let paused = run.paused(at: endedAt)
        let paced = run.pacedSeconds
        problems.attempt(.notSaved("the end of the session")) { [journal, record] in
            try journal.leave(left, at: endedAt)
            try journal.end(
                record, as: PracticeSession.Ending(rawValue: ending.rawValue) ?? .finished,
                at: endedAt, pausedSeconds: paused, stepSeconds: paced)
        }
        problems.attempt(.notRead("your longest clean run")) { [self] in
            longestCleanRun = try journal.longestCleanRun(
                in: record, passingAt: rules.cleanToPass)
        }
        wakeLock.hold(false)
    }

    /// Saves how the session felt, and the same for its song when it has
    /// one: one question asks about both.
    func save(feeling: PracticeSession.Feeling?, note: String) {
        problems.attempt(.notSaved("how the session felt", of: record.id)) { [journal, record] in
            try journal.rate(record, feeling: feeling, note: note)
        }
        guard let feeling, let person = record.person, let path = record.songPath else { return }
        problems.attempt(.notSaved("how the song felt", of: record.id)) { [journal, record] in
            try journal.rate(song: path, in: record, for: person, feeling: feeling)
        }
    }
}

/// Marking a run, or answering what a review's run through asks.
extension SessionModel {
    /// Records a rep in the current step, however it was asked for (a
    /// button, a key or a pedal); asked how a review's missed run ended,
    /// the mark is the answer.
    func record(_ rep: Rep) {
        // A held key repeats far faster than anyone marks a run, or answers
        // a question: only a press counts.
        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        if run.runThrough?.isAsking == true { return answerRunThrough(with: rep) }
        mark(rep)
        noteQuestion()
    }

    /// Gives the review's run through `answer`, over what it played as
    /// it was marked, and keeps it as answered
    /// (SessionModel+Review.swift); refused, nothing changes.
    func answer(_ answer: RunThroughAnswer) {
        do throws(SessionRun.Failure) {
            switch answer {
            case .ended(let miss):
                try run.answerRunThrough(miss)
            case .slipped(let part):
                try run.runThroughSlipped(in: part)
            }
        } catch {
            return Self.nothingToDo(error)
        }
        noteQuestion()
        keepRunThrough()
    }
}

/// What was practiced before the session, read as it starts.
extension SessionModel {
    /// Reads the song's practice before this session, and the review's
    /// song's: as it starts, and again once a correction of a tempo moves
    /// the tempos it was held at.
    func readSongBefore() {
        guard let person = record.person else { return }
        if let songPath {
            problems.attempt(.notRead("how far this song is past full speed")) { [self] in
                songBefore = try SongPracticed(
                    of: songPath, for: person, in: journal, before: record.startedAt,
                    inARow: rules.cleanToPass)
            }
        }
        // A review's song with how its reviews went, which `songBefore`
        // leaves out: today's song too, when a play-through plays it.
        for path in Set(reviews.compactMap { $0?.path }) {
            problems.attempt(.notRead("where the review's song was left off")) { [self] in
                let practiced =
                    path == songPath
                    ? songBefore
                    : try SongPracticed(
                        of: path, for: person, in: journal, before: record.startedAt,
                        inARow: rules.cleanToPass)
                reviewSongsBefore[path] = try practiced.withReviews(
                    of: path, for: person, in: journal, before: record.startedAt)
            }
        }
    }
}
