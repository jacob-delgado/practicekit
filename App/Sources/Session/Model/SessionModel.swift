import AppKit
import Coaching
import Foundation
import Journal
import Library
import Metronome
import Observation
import Practice
import PracticeVocabulary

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
    var missesFound: [Int: [SectionID: Int]] = [:]
    /// Whether Choose Part is open over such a step.
    var isChoosingPart = false
    /// What each step has had set up once, as a player first showed its
    /// song: its left-off tempo, and its cold run set up to count.
    @ObservationIgnored var stepSetUps = StepSetUps()
    /// Each step's set-up for a run that tests its song, held for the run
    /// only (SessionModel+TestSetUp.swift).
    var testSetUps = TestSetUps()
    /// The song's name as the library shows it, or its folder's when the
    /// library has it no more; nil without a song.
    let songName: String?
    /// The session as it runs: its state, steps, time and coaches
    /// (Practice's ``SessionRun``). Changed only by the model's own files
    /// (SessionModel+Ending, +Help), which Swift's private can't span.
    var run: SessionRun
    /// The moment the views show the session at, advanced each second;
    /// set only by the model's own files, as `run` is.
    var now: Date
    /// Today's goals met and set, for the summary; nil on a day with none.
    /// Read as the summary draws, so goals ticked off as the session ended
    /// count.
    var goalsToday: (met: Int, total: Int)? {
        let person = record.person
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
    /// The ended session's longest clean run, for the summary; set as it
    /// ends (SessionModel+Ending).
    var longestCleanRun: CleanRun?

    /// The method's numbers the session coaches by.
    let rules: PracticeRules
    let journal: Journal
    let problems: PersonProblems
    /// The scale step's scale and gate, when the plan has a scale step.
    let scales: ScaleModel?
    /// A long day's last scale step: the scale the day worked on,
    /// recalled; made as the step is first entered, once that is known.
    private(set) var scalesFromMemory: ScaleModel?
    /// Each chord changes step's model, by the song's folder name or the
    /// pair's change.
    @ObservationIgnored private var chordSteps: [String: ChordStepModel] = [:]
    @ObservationIgnored let wakeLock = WakeLock(reason: "Practicing a guided session")
    /// What each step reviews, by its place: what a review step plays in
    /// turn (``PlanTargets/reviewTargets(of:)``), nil for any other step.
    let reviews: [ReviewTarget?]
    /// The song's practice before this session, read as it starts: how
    /// far it is past full speed.
    private(set) var songBefore = SongPracticed()
    /// Each review's song's practice before this session:
    /// where a play-through was left off, where its last run slipped, and
    /// how its earlier reviews ended.
    private(set) var reviewSongsBefore: [SongID: SongPracticed] = [:]
    /// Whether the review's question showing takes an answer yet
    /// (``QuestionGate``): set as a mark or an answer shows a question or
    /// none, and opened once it has shown for the gate's delay.
    var questionGate = QuestionGate.noQuestion
    /// Focus: the current step fills the window, with the step list at the side.
    var isFocused = false
    /// Whether the person keeps the mixer open, from step to step, as an
    /// inspector keeps its state in a window: the window's sidebar gives
    /// way to it on the session's screen, whatever the step shows.
    private(set) var mixerKeptOpen = false
    /// Whether the step's player shows its mixer: kept open across the
    /// steps, shown only while a step plays a song.
    var showsMixer: Bool {
        get { mixerKeptOpen && stepSongPlayability == .playable }
        set { mixerKeptOpen = newValue }
    }

    init(
        journal: Journal, problems: PersonProblems, person: Person,
        plan: ApprovedPlan, songID: SongID?, songName: String?, details: [String?],
        targets: PlanTargets, rules: PracticeRules, playableSongs: Set<SongID>,
        stepClick: any StepClick, at date: Date = .now
    ) throws {
        self.stepClick = stepClick
        self.journal = journal
        self.problems = problems
        songsPlayable = SongsPlayable(playable: playableSongs)
        let items = targets.items(of: plan.steps.map(\.step))
        let planned = zip(plan.steps, items).map { planned, item in
            SessionStep.Plan(
                step: planned.step.methodStep, minutes: planned.minutes, item: item,
                exerciseID: planned.step == .drill(.warmUp) ? WarmUp.exercise(on: date).id : nil)
        }
        record = try journal.startSession(for: person, song: songID, steps: planned, at: date)
        reviews = targets.reviewTargets(of: plan.steps.map(\.step))
        kinds = plan.steps.map(\.kind)
        self.details = details
        self.songName = songName ?? (songID == nil ? nil : Song.untitled)
        self.rules = rules
        let started = SessionRun(
            plan: plan, rules: rules, at: date, minuteLength: Self.secondsPerMinute)
        run = started
        stepPlaying = StepPlaying(step: started.index)
        now = date
        scales = plan.steps.lazy.compactMap(\.step.scaleChoice).first.map {
            ScaleModel(journal: journal, person: person, choice: $0, rules: rules, on: date)
        }
        if let first = record.orderedSteps.first {
            problems.attempt(.notSaved("the start of the first step")) {
                try journal.enter(first, at: date)
            }
        }
        if let songID {
            problems.attempt(.notRead("whether today's cold run is played")) { [self] in
                // A later sitting plays the song warm: its first run is a rep.
                let played = try journal.hasPlayedColdRun(
                    ofSong: songID, for: person, onDayOf: date)
                if played { run.coldRunPlayedEarlier() }
                startsWithDaysColdRun = !played
            }
        }
        readSongBefore()
        wakeLock.hold(true)
        if let scales { clickFollows(scales) }
        stepClick.sessionStepBegan(tempo: clickTempo)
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

    /// Which songs can play, and how (``SongsPlayable``): the library's
    /// with their tracks (``libraryChanged(playable:)``), those the player
    /// couldn't open, and those played with the click instead.
    private(set) var songsPlayable: SongsPlayable
    /// How the step's song plays now.
    var stepSongPlayability: SongsPlayable.Playability {
        songsPlayable.playability(ofSong: stepSong?.song, for: step)
    }
    /// Whether the step plays a song that can't play now: its separated
    /// tracks are gone, the player couldn't open it, or the song is gone;
    /// unless it is played with the click instead.
    var stepSongBlocksRuns: Bool { stepSongPlayability.blocksRuns }
    /// The song the step plays: a song step's, or the song the review is
    /// of.
    var stepSong: SongFocus? { song(ofStep: run.index) }
    /// The chord changes step for `source`, made once each; nil without a
    /// person to record for.
    func chords(for source: ChordStepModel.Source) -> ChordStepModel? {
        let key =
            switch source {
            case .song(let song): Self.chordStepKey(.fromSong, songID: song.id)
            case .pair(let change): Self.chordStepKey(.pair(change), songID: nil)
            }
        if let existing = chordSteps[key] { return existing }
        let person = record.person
        let model = ChordStepModel(
            journal: journal, problems: problems, person: person, source: source,
            silent: Self.isSilent)
        model.followYourCapo(capoOnYourGuitar ?? 0)
        chordSteps[key] = model
        return model
    }

    /// Where `chordSteps` keeps the step drilling `choice`: by the song
    /// (`songID`) or the pair's change.
    private static func chordStepKey(_ choice: Drill.ChangeChoice, songID: SongID?) -> String {
        switch choice {
        case .fromSong: songID?.folderName ?? ""
        case .pair(let change): "→" + change.id
        }
    }

    /// Holds each chord minute, and the scale review's, while the session
    /// isn't running, and runs it on once it is again.
    func holdMinutes(at date: Date) {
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

    /// The click, told as each step begins, as its tempo changes within
    /// it, and as the steps end (``StepClick``).
    let stepClick: any StepClick
    /// How the step's song plays, as the players and the click showing it
    /// say, and as the last of them to close showed it
    /// (``StepPlaying``): a run marked on any screen is credited from it.
    /// Changed only by ``changePlaying(_:)``, so every change is followed.
    private(set) var stepPlaying: StepPlaying<HowPlayed>
    /// How the step's song plays (``StepPlaying/playing``): its tempo at
    /// the player's speed, its own (full speed), and whether its guitar
    /// part is silent, as the player or the click showing it plays it,
    /// else as the last player closed on this step showed it; no tempo,
    /// and the guitar heard, with neither. A rep of a step that plays the
    /// song keeps the slowest tempo played since the last, and the guitar
    /// off only if it was off all along (``takePlayed(forRun:)``), or
    /// these with nothing played, for best clean tempo and the cold run
    /// with the guitar off; its full speed is what the coach says a run's
    /// tempo against, and sizes its help's slowing down by.
    var songPlaying: HowPlayed { stepPlaying.playing ?? HowPlayed() }
    /// The session's song's full speed, as last shown while a step played
    /// it: the cold run and Session Saved say tempos against it on any
    /// step, where ``songPlaying`` has the song showing now, another's in
    /// a review and none in a drill.
    private(set) var sessionSongFullSpeedBPM: Int?
    /// Whether the session's song's tempo is known or only estimated, as
    /// last shown with its full speed: the coach and Session Saved say its
    /// tempos "about" while estimated, as the Speed row does.
    private(set) var sessionSongTempoCertainty = TempoCertainty.known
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
    /// The session's song as played before it, read as it starts, and
    /// again once a correction of the song's tempo moves its tempos: what
    /// a passing step's ladder steps from (SessionModel+Ladder.swift). Nil
    /// until read.
    @ObservationIgnored var songHistoryBefore: SongHistory?
    /// The player showing the step's song, which says what a run played
    /// on it covered; nil while it shows another song or none. Set with
    /// ``stepPlaying`` as a player shows the song (``playerShows(_:)``).
    @ObservationIgnored private(set) weak var stepPlayer: (any StepPlayer)?
    /// The capo on the person's guitar, from the player showing the
    /// session's song in standard tuning; nil otherwise. The song's chord
    /// changes with no way chosen yet are shown behind it.
    var capoOnYourGuitar: Int? {
        didSet {
            guard capoOnYourGuitar != oldValue else { return }
            for chords in chordSteps.values { chords.followYourCapo(capoOnYourGuitar ?? 0) }
        }
    }
    /// The click heard, the metronome's or the song's as it plays in a
    /// step with its own tempo, and the song's as it played there, until
    /// the rep is marked or the step changes.
    var tempoHeard = TempoHeard()
    /// The tempo each rep of any step but the song's (a scale, a warm-up,
    /// chord changes) is kept with (``TempoHeard/forARep``).
    var clickBPM: Int? { tempoHeard.forARep }

    /// The session's song.
    var songID: SongID? { record.songID }

    /// Notes what the player made of `song`: one it couldn't read takes no
    /// runs, until it loads.
    func playerLoaded(_ song: SongID, phase: PlayerModel.Phase) {
        switch phase {
        case .failed: songsPlayable.playerFailed(song)
        case .ready: songsPlayable.playerOpened(song)
        case .loading: break
        }
    }

    /// Records a rep in the current step; nothing while paused or ended,
    /// on a step that counts none, or on a song that can't play.
    private func mark(_ rep: Rep) {
        guard !stepSongBlocksRuns else { return }
        if markFromMemory(rep) { return }
        // Refused (paused, and pressed by a pedal, say), a run leaves what
        // was played since the last for the next to cover.
        guard run.canRecordRep else { return }
        let step = record.orderedSteps[run.index]
        let played = takePlayed(forRun: rep)
        let recorded: RepCoach.Recorded
        do {
            recorded = try run.record(
                rep, over: played.covering, runningThrough: runThroughPlaying)
        } catch {
            return Self.nothingToDo(error)
        }
        stepPlayer?.runMarked()
        // A set-up is for the run after it: the cold run, a review's run
        // through, the once more.
        let keyBack = dropTheTestSetUp(onStep: run.index, as: .runPlayed)
        if played.covering != .wholeSong { hasPlayedALoop = true }
        let tempo = run.step.kind.repTempo(songBPM: played.tempoBPM, clickBPM: clickBPM)
        // A song's run keeps its share of full speed, so a correction
        // saved before Try Again saves it reads it anew, as the rest.
        let kept = played.repTempo(in: run.step.kind, clickBPM: clickBPM)
        tempoHeard.repMarked()
        let date = Date.now
        problems.attempt(.notSaved("your rep")) { [journal] in
            try journal.recordRep(
                clean: rep == .clean, coldRun: recorded.wasColdRun, tempo: kept,
                guitar: played.guitar, keyShiftSemitones: played.keyOffTheBands.semitones,
                covering: played.coverage,
                over: played.covering.loop, in: step, at: date)
        }
        if run.step.kind == .scale { stepScales?.record(rep, tempoBPM: tempo, at: date) }
        // Only a step that plays the song has a first run.
        if recorded.wasFirstRun { noteFirstRun(played: played, at: tempo, on: date) }
        // One announcement, as two in a row cut each other off: a run
        // through says Key's return with what it asks next.
        Self.announce(
            [
                recorded.wasColdRun ? coldRunMilestoneSaid : nil,
                recorded.run == .runThrough ? runThroughSaid(keyBack: keyBack) : keyBack,
            ].compactMap(\.self).joined(separator: " "))
        keepReviewRun(recorded.run)
        if recorded.broughtHelp { noteHelpShown() }
        if rep == .clean, run.coach.hasPassed { noteLadder() }
    }

    /// Keeps how the step's first run was played, at `tempo` on `date`,
    /// to compare the runs after it with.
    private func noteFirstRun(played: HowPlayed, at tempo: Int?, on date: Date) {
        firstRuns[run.index] = FirstRun(
            played: HowPlayed(
                tempoBPM: tempo, fullSpeedBPM: played.fullSpeedBPM,
                tempoCertainty: played.tempoCertainty, guitar: played.guitar,
                keyShift: played.keyShift, bandsKey: played.bandsKey, covering: played.covering,
                backing: played.backing),
            at: date)
    }
}

/// How the step's song plays, and the player showing it, followed as
/// they change: this file holds what may set them, so the player and
/// how it plays it are set together; the runs, closings and set-ups
/// that change how it plays are in SessionModel+Played.swift, and
/// ``go(to:)`` moves it on to another step.
extension SessionModel {
    /// `player` shows the step's song, as it plays it now: newly handed
    /// over, or playing it otherwise. The window says so on every screen.
    /// A player newly handed over forgets what it played before: looping
    /// the chorus before the session, or in a step with no song, is none
    /// of this step's runs.
    func playerShows(_ player: any StepPlayer) {
        let earlier = stepPlayer
        stepPlayer = player
        changePlaying { $0.playerShows(player.playing) }
        if player !== earlier { handedOver(from: earlier) }
    }

    /// No player shows the step's song: the window shows another screen,
    /// or another song.
    func noPlayerShows() {
        let earlier = stepPlayer
        stepPlayer = nil
        changePlaying { $0.noPlayerShows() }
        if earlier != nil { handedOver(from: earlier) }
    }

    /// The player showing the step's song, newly handed over from
    /// `earlier`: it forgets what it played before, a long day's step on
    /// the part missed most finds its part, as the player can say the
    /// song's parts, and a cold run that can count is set up, or the
    /// step's set-up held on it.
    private func handedOver(from earlier: (any StepPlayer)?) {
        if stepPlayer !== earlier { stepPlayer?.forgetPlayed() }
        findThePartMissedMostIfDue()
        setUpTheTestIfDue()
    }

    /// Moves the step's playing by `transition` (SessionModel+Played.swift),
    /// and follows how the song plays after it.
    func changePlaying<Result>(_ transition: (inout StepPlaying<HowPlayed>) -> Result) -> Result {
        let before = songPlaying
        let result = transition(&stepPlaying)
        followPlaying(from: before)
        return result
    }

    /// Follows how the step's song plays now, where it played as `before`:
    /// the session's song's full speed, and the coaches'; a plain loop
    /// saved as a section takes the step's runs over it along; and the
    /// step's ladder is worked out again against a full speed changed.
    private func followPlaying(from before: HowPlayed) {
        guard songPlaying != before else { return }
        if stepSong?.song == songID, let fullSpeed = songPlaying.fullSpeedBPM {
            sessionSongFullSpeedBPM = fullSpeed
            sessionSongTempoCertainty = songPlaying.tempoCertainty
        }
        run.songPlays(atFullSpeed: songPlaying.fullSpeedBPM)
        carryRuns(from: before.covering)
        if songPlaying.fullSpeedBPM != before.fullSpeedBPM { fullSpeedShowingChanged() }
    }

    /// The song plays over what it does now, where it played over
    /// `earlier`: when that was a plain loop since saved as a section, the
    /// step's last runs over it carry over, counted on as the section's,
    /// and every run over that loop of the song is marked as its in the
    /// journal, earlier days' too, so they're charted.
    private func carryRuns(from earlier: PlayedStretch) {
        let now = songPlaying.covering
        guard case .section(let id, let name, let loop) = now, now.isSaved(from: earlier),
            let song = song(ofStep: run.index)?.song
        else { return }
        let person = record.person
        run.carryRuns(from: earlier, to: now)
        problems.attempt(.notSaved("your runs as \(name)'s")) { [journal] in
            try journal.markLoopRuns(over: loop, ofSong: song, for: person, asSection: id)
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
    /// Goes to step `step` at `date`, now but in a preview that began
    /// earlier; nothing once the session has ended.
    func go(to step: Int, at date: Date = .now) {
        let from = run.index
        do { try run.go(to: step, at: date) } catch { return Self.nothingToDo(error) }
        guard from != run.index else { return }
        now = date
        tempoHeard.stepChanged()
        Self.announce(dropTheTestSetUp(onStep: from, as: .stepLeft))
        stepPlayer?.endTheRun()
        stepPlayer?.forgetPlayed()
        changePlaying { $0.stepChanged(to: run.index) }
        showClickInstead()
        if ladders[run.index] == nil, run.coach.hasPassed { noteLadder() }
        recallTheScaleIfDue()
        findThePartMissedMostIfDue()
        setUpTheTestIfDue()
        stepClick.sessionStepBegan(tempo: clickTempo)
        // While paused, at the moment the pause began: no activity falls
        // inside a pause, should the session be ended at launch instead.
        let moment = run.standing(at: date)
        let left = record.orderedSteps[from]
        let entered = record.orderedSteps[step]
        let tuning = run.tuningSeconds
        problems.attempt(.notSaved("the move to another step")) { [journal, record] in
            try journal.leave(left, at: moment)
            try journal.enter(entered, at: moment)
            try journal.saveTuning(record, seconds: tuning)
        }
    }

    /// Makes the recall of the scale the day worked on, as a long day's
    /// last scale step is first entered.
    private func recallTheScaleIfDue() {
        guard case .scaleFromMemory = run.step.step, scalesFromMemory == nil,
            let step = scales?.step
        else { return }
        let person = record.person
        let recall = ScaleModel(
            journal: journal, person: person, recalling: step, rules: rules, on: now)
        clickFollows(recall)
        scalesFromMemory = recall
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
        keep(
            scales.step?.title ?? ScalePath.title, item: scales.step.map { .scale(id: $0.id) },
            as: "the scale chosen")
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
        let song = songName ?? Song.untitled
        keep(
            focus.part.map { "\(song), \($0.name)" } ?? song, item: focus.item,
            as: "the part")
        return true
    }

    /// Keeps `item`, `title` in words, as what the step on now works on,
    /// in its list and for the report, saying `what` wasn't saved should
    /// it not be.
    private func keep(_ title: String, item: PracticeItem?, as what: String) {
        details[run.index] = title
        problems.attempt(.notSaved(what)) { [journal, record, index = run.index] in
            try journal.change(stepAt: index, of: record, to: item)
        }
    }
}

/// The chord changes step's changes, chosen again in the step.
extension SessionModel {
    /// Whether Choose Changes… opens: on a chord changes step, running.
    var canChooseChanges: Bool {
        guard case .drill(.changes) = run.step.step else { return false }
        return !isPaused && !isEnded
    }

    /// Drills `choice` in the chord changes step for the rest of the
    /// session, and keeps it as what the step was, for the report.
    func chooseChanges(_ choice: Drill.ChangeChoice) {
        guard case .drill(.changes(let before)) = practiceStep, choice != before else { return }
        // A minute under way on the changes before is left, uncounted.
        chordSteps[Self.chordStepKey(before, songID: songID)]?.stopDrill()
        changesChosen[run.index] = choice
        let step = PracticeStep.drill(.changes(choice))
        guard let title = step.detail(pathScale: nil, review: nil, on: now, songs: []) else {
            details[run.index] = nil
            return
        }
        keep(
            title, item: step.item(pathScale: nil, review: nil), as: "the changes chosen")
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
    /// Where the step's coach is, as its panel shows it, and what Return
    /// and Delete do there (``CoachStage``).
    var coachStage: CoachStage {
        CoachStage(of: run, scaleAwaitsRunFromMemory: stepScales?.awaitsColdRun == true)
    }
    var canGoBack: Bool { run.canGoBack }
    var canGoForward: Bool { run.canGoForward }
    /// Whether a rep can be counted now: running, on a step that counts
    /// them, whose song can play.
    var canRecordRep: Bool { run.canRecordRep && !stepSongBlocksRuns }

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
        if coachStage.keys.answerAQuestion { return answerRunThrough(with: rep) }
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
        Self.announce(runThroughSaid(keyBack: nil))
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
        let person = record.person
        if let songID {
            problems.attempt(.notRead("how far this song is past full speed")) { [self] in
                try readSongHistoryBefore(of: songID)
            }
        }
        // A review's song with how its reviews went, which `songBefore`
        // leaves out: today's song too, when a play-through plays it.
        for reviewed in Set(reviews.compactMap { $0?.song }) {
            problems.attempt(.notRead("where the review's song was left off")) { [self] in
                let practiced =
                    reviewed == songID
                    ? songBefore
                    : SongPracticed(
                        of: reviewed,
                        try journal.songHistory(
                            of: reviewed, for: person, before: record.startedAt,
                            inARow: rules.cleanToPass))
                reviewSongsBefore[reviewed] = try practiced.withReviews(
                    of: reviewed, for: person, in: journal, before: record.startedAt)
            }
        }
    }
}

extension SessionModel {
    /// Reads `songID`'s history before the session, and keeps it, with
    /// what it says of the song.
    @discardableResult
    func readSongHistoryBefore(of songID: SongID) throws -> SongHistory {
        let history = try journal.songHistory(
            of: songID, for: record.person, before: record.startedAt, inARow: rules.cleanToPass)
        songHistoryBefore = history
        songBefore = SongPracticed(of: songID, history)
        return history
    }
}

/// Which songs can play, and how: the session changes ``songsPlayable``
/// here alone.
extension SessionModel {
    /// The library changed, on any screen: `playable` are the songs whose
    /// tracks are there now. The step's song, played with the click while
    /// its tracks were gone, is the click's no longer once they're back.
    func libraryChanged(playable: Set<SongID>) {
        followingTheClickTempo {
            songsPlayable.libraryChanged(playable: playable)
            showClickInstead()
        }
    }

    /// Plays the step's song with the click in place of its tracks, on
    /// this step and every later one on it that counts runs: the click
    /// starts at `bpm`, and runs are said against `fullSpeedBPM`.
    func playWithClick(at bpm: Int, fullSpeedBPM: Int) {
        guard let song = stepSong?.song else { return }
        followingTheClickTempo {
            songsPlayable.playWithClick(
                .init(bpm: bpm, fullSpeedBPM: fullSpeedBPM), forSong: song)
            showClickInstead()
        }
    }
}
