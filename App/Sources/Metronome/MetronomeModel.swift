import AudioEngine
import Foundation
import Journal
import Metronome
import Observation
import PracticeVocabulary
import SwiftUI

/// The metronome window's state: the settings, start and stop, tap tempo,
/// and the beat lights.
@MainActor
@Observable
final class MetronomeModel {
    var settings = MetronomeSettings() {
        didSet {
            // A lead-in keeps its own until it ends, so it lasts as long as
            // what it counts in was promised.
            if !click.isLeadingIn { player?.settings = settings }
            if settings.sound == .spoken { prepareSpokenCount() }
        }
    }
    /// Stopped, clicking, or counting something in by the settings it
    /// began with. Each change holds the clicks again once the player has
    /// taken it up, never before: a song's own click let go before the
    /// metronome stops would be heard with it
    /// (``ClickOwners/holdTheClicks()``).
    private(set) var click = ClickState.stopped
    private(set) var beat: Int?
    /// The settings a lead-in under way counts by, until it ends; nil
    /// with none under way.
    var leadInSettings: MetronomeSettings? { click.leadInSettings }

    /// Whether the person has the click running.
    var isRunning: Bool { click.isRunning }
    /// The songs open, a window each, in the order they opened: the view
    /// that shows each says so as it opens and closes (``open(_:)``,
    /// ``close(_:)``). The last is the song beside the click
    /// (``ClickOwners/songBeside``), whose own click is the click while it
    /// has found beats: ⌘K, the Metronome window, a step and a sound all
    /// read that one; the bar reads the song in its own window.
    var songsBeside = SongsBeside<PlayerModel>()
    /// Which song's own click is heard while several are on, each in its
    /// own window (``ClickOwners/holdTheClicks()``).
    @ObservationIgnored var ownClickHeard = OwnClickHeard<PlayerModel>()
    /// The tempo taken from a song without beats, and whose: only that
    /// song's speed moves it. Observed, as the bar says while it follows.
    private var tempoFromSong = TempoFromSong<SongID>()
    /// The tempo of the session's step, while it has one of its own: the
    /// click is the step's then (``ClickHandOff/stepsClick(bpm:isRunning:)``).
    var stepTempoBPM: Int?
    /// Whether the metronome is held silent, running or not, while a song
    /// plays on its beats in a step (``ClickHandOff/holdsTheMetronome``):
    /// running, it starts again from a bar's first beat as it's let go.
    @ObservationIgnored private var isHeld = false {
        didSet {
            guard isHeld != oldValue, let player else { return }
            if isHeld {
                player.stop()
            } else if isRunning {
                player.settings = settings
                latestStart = (player.start(), .songLettingGo)
            }
        }
    }

    /// Why the metronome cannot play, if it cannot: its player couldn't
    /// reach the speakers, as with no sound device, so it never runs until
    /// ``tryAgain()`` makes one that can.
    var problem: String? {
        player == nil
            ? "The metronome could not reach your speakers or headphones. Check Sound settings, then try again."
            : nil
    }
    /// Each time ⌘K or the bar's No Click Sound still couldn't reach the
    /// speakers: counted, as an event is, so VoiceOver hears each, its
    /// focus brought to the Metronome window's reason, or the reason said
    /// where it's on it already (``MetronomeProblem``).
    private(set) var whyAsked = 0

    /// Asks the Metronome window to show why the click can't play.
    func askWhy() { whyAsked += 1 }
    /// The speed trainer's count of clean runs in a row.
    private(set) var trainer = MetronomeTrainer()
    /// How many times someone else has been chosen, counted: a switch
    /// stops the click for good, so a sound that took over from it before
    /// doesn't give it back after.
    @ObservationIgnored private(set) var personSwitches = 0
    /// Whether Clean and Miss count now: the speed trainer is on and the
    /// metronome is clicking.
    var canRecordRun: Bool { isRunning && settings.trainerStepBPM > 0 }

    /// The click's player; nil while none could reach the speakers.
    private var player: MetronomePlayer?
    @ObservationIgnored private let makePlayer: @MainActor () throws -> MetronomePlayer
    /// The player's start playing now, and what started it, which says
    /// whether a run marked in its count-in is refused (``ClickStarter``);
    /// nil before the first.
    @ObservationIgnored private var latestStart: (start: MetronomePlayer.Start, by: ClickStarter)?
    private var tapper = TapTempo()
    @ObservationIgnored private var isPreparingWords = false

    /// A metronome on the speakers, or rendering offline for a preview.
    convenience init(offline: Bool = false) {
        let output: PracticePlayer.Output = offline ? .offline : .speakers
        self.init(makePlayer: {
            #if DEBUG
                // The test's sound output refuses every player.
                if UITestLibrary.metronomeUnavailable { throw MetronomePlayer.Failure.noOutput }
            #endif
            return try MetronomePlayer(output: output)
        })
    }

    /// A metronome whose player `makePlayer` makes, now and at each
    /// ``tryAgain()``.
    init(makePlayer: @escaping @MainActor () throws -> MetronomePlayer) {
        self.makePlayer = makePlayer
        #if DEBUG
            // The test's sound output refuses the first player only.
            if UITestLibrary.metronomeUnavailableAtFirst { return }
        #endif
        tryAgain()
    }

    /// Makes the click's player again, when none could reach the speakers:
    /// the problem goes once one does.
    func tryAgain() {
        guard player == nil else { return }
        do {
            let made = try makePlayer()
            made.settings = settings
            player = made
        } catch {
            // Still unreachable: ``problem`` goes on saying so.
            return
        }
        if settings.sound == .spoken { prepareSpokenCount() }
    }

    /// Try Again, pressed in the Metronome window, or Space there: the
    /// player made again, and a click still unable to play says so to
    /// VoiceOver again, as the same sentence moves nothing it would read.
    func tryAgainAsked() {
        tryAgain()
        if let problem { AccessibilityNotification.Announcement(problem).post() }
    }

    /// The measured delay before a click is heard, for display.
    var latency: Duration? { player?.outputLatency }

    /// A clean run: after enough in a row, the trainer steps the tempo up.
    /// Nothing in the click's count-in, as none of the run can have been
    /// played: a pedal pressed early marks nothing.
    func clean() {
        guard takesARun else { return }
        trainer.clean(&settings)
    }

    /// A run with a mistake: the tempo holds and the count starts again.
    /// Nothing in the click's count-in, as with Clean.
    func miss() {
        guard takesARun else { return }
        trainer.miss()
    }

    /// Whether Clean or Miss counts a run now: as ``canRecordRun`` says,
    /// and not in the count-in of a start a run is played after
    /// (``ClickStarter/countsInATrainersRun``). The menu's Clean and Miss
    /// stay lit meanwhile, as ``canRecordRun`` says, for the count-in's
    /// few seconds: dimmed, Return would beep.
    private var takesARun: Bool {
        canRecordRun && !countsInARun(where: \.countsInATrainersRun)
    }

    /// Starts or stops the click; during a lead-in, whether it clicks on
    /// after it, the lead-in counting on undisturbed. A click lent out
    /// (``lend()``) is taken back, still whose it was. One step of the hand-off
    /// (``ClickOwners/carryOut(_:)``), which holds the clicks after it.
    func toggle() {
        guard let player else { return }
        owner = owner.takenBack()
        click = click.toggled()
        switch click {
        case .running:
            player.settings = settings
            if !isHeld { latestStart = (player.start(), .person) }
        case .stopped: player.stop()
        case .leadingIn: player.settings = click.playing(settings)
        }
    }

    /// Whose the click is: a step's it started, so leaving it stops that
    /// one, never one the person started themselves, or the person's; and
    /// whether a sound that clicks the beat itself has it, to give back
    /// when it stops.
    @ObservationIgnored private var owner = MetronomeOwner.kept(.person)

    /// Stops a running click for a sound that clicks the beat itself, which
    /// ``giveBack()`` starts again.
    func lend() {
        guard isRunning else { return }
        toggle()
        owner = owner.lent()
        holdTheClicks()
    }

    /// Starts the click a sound had (``lend()``), unless it has been the
    /// person's or the step's to stop since: the song's own, if a song
    /// with found beats is open by now (``ClickHandOff/clickAskedFor()``).
    func giveBack() {
        guard owner.isLent else { return }
        owner = owner.takenBack()
        starting(by: .soundGivingItBack) { Click(metronome: self).askForTheClick() }
    }

    /// Does `change`, whose start of the click, if it makes one, is
    /// `starter`'s, whoever it starts it through.
    @discardableResult
    private func starting<Result>(by starter: ClickStarter, _ change: () -> Result) -> Result {
        let before = latestStart?.start
        let result = change()
        if let after = latestStart?.start, after != before { latestStart = (after, starter) }
        return result
    }
    /// The clicks a beat the steps set aside, to give back.
    @ObservationIgnored private var stepTime = StepTime()

    /// Keeps time for a session step: a step with a tempo of its own has
    /// the click, starting the metronome at its tempo, once a beat, and
    /// holding a song's own click silent meanwhile, never turning it on or
    /// off; leaving it stops a click the step started, never one the
    /// person started themselves, and gives back the clicks a beat they
    /// chose. A step with no tempo after one with none has no click to
    /// stop, and leaves a click the person lent to a sound theirs to have
    /// back.
    private func follow(stepTempo: Int?) {
        guard stepTempo != nil || stepTempoBPM != nil else { return }
        stepTime.follow(stepTempo, in: &settings)
        guard let stepTempo else {
            stepsEnded(started: owner.startedByAStep)
            owner = owner.stepsEnded()
            return
        }
        let started = starting(by: .step) { stepBegan(atBPM: stepTempo) }
        owner = owner.stepBegan(started: started)
    }

    /// The view showing `song` opened it: its own click is the click
    /// beside the metronome, and takes over from it in the same call as
    /// the song starts playing on its found beats
    /// (``ClickHandOff/songStartedPlaying()``), so the metronome stops as
    /// the song starts and the click never switches a beat into it.
    func open(_ song: PlayerModel) {
        song.onPlaysOnItsBeats = { [weak self, weak song] in
            guard let self, let song else { return }
            songStartedPlaying(song)
        }
        // A step's click held silent as the song played comes back.
        song.onPaused = { [weak self] in self?.holdTheClicks() }
        song.onTempoHeardChanged = { [weak self, weak song] in
            guard let self, let song else { return }
            followTempoHeard(in: song)
        }
        songOpened(song)
    }

    /// The view showing `song` closes it: no click follows it any more,
    /// the song opened before it is beside the metronome if it was, and
    /// its click played on while paused stops, so none is heard from a
    /// song no window shows.
    func close(_ song: PlayerModel) {
        song.onPlaysOnItsBeats = nil
        song.onPaused = nil
        song.onTempoHeardChanged = nil
        songClosed(song)
    }

    /// The tempo `song` plays at changed, its speed or its tempo: the
    /// metronome follows it while it still clicks at the tempo it took
    /// from that song, never at a step's own.
    private func followTempoHeard(in song: PlayerModel) {
        guard stepTempoBPM == nil, let bpm = song.song.tempo.fullSpeedBPM,
            let tempo = tempoFromSong.following(
                song.song.id, playingAt: (Double(bpm) * song.speed).rounded(),
                metronomeAt: settings.tempoBPM)
        else { return }
        settings.tempoBPM = tempo
    }

    /// Whether the metronome follows `song`'s speed, at the tempo it took
    /// from it, which the bar says; never at a step's own tempo.
    func isFollowing(_ song: PlayerModel) -> Bool {
        stepTempoBPM == nil
            && tempoFromSong.isFollowing(song.song.id, metronomeAt: settings.tempoBPM)
    }

    /// Tap Tempo: the person's own tempo, within 30–240.
    func tap() {
        if let tempo = tapper.tap(at: ProcessInfo.processInfo.systemUptime) {
            settings.chooseTempo(tempo)
        }
    }

    /// − or +: the person's own tempo, within 30–240.
    func nudge(_ bpm: Double) {
        settings.nudgeTempo(by: bpm)
    }

    /// The tempo as − and + step it (``PlusMinus``): a tempo set here is
    /// a nudge from the one now, so a song's or a step's tempo outside
    /// 30–240 moves into it, never the other way
    /// (``MetronomeSettings/nudgeTempo(by:)``).
    var steppedTempo: Double {
        get { settings.tempoBPM }
        set { nudge(newValue - settings.tempoBPM) }
    }

    /// Steps beat `beat` on through strong accent, accent, normal and
    /// silent.
    func cycle(beat: Int) {
        settings.cycleEmphasis(ofBeat: beat)
    }

    /// Renders the spoken count's words once, the first time it is chosen;
    /// it clicks until they are ready.
    private func prepareSpokenCount() {
        guard let player, !player.hasSpokenWords, !isPreparingWords else { return }
        isPreparingWords = true
        Task {
            if let words = await SpokenCount.render(sampleRate: player.sampleRate) {
                player.use(words)
            }
            isPreparingWords = false
        }
    }

    /// Reads the beat the audio thread last played, for the lights.
    func pollBeat() {
        beat = player?.beat
    }

    /// The timer that ends the lead-in under way once it is over; nil
    /// with none.
    @ObservationIgnored private var leadInEnd: Task<Void, Never>?

    /// Counts in something that starts on the bar after it, as the click
    /// counts itself in (``MetronomeSettings/leadInBars``), from the first
    /// beat of a bar: a click running goes on after it; otherwise the
    /// clicks stop with it. Returns how many seconds it lasts; none when
    /// the click can't play.
    func leadIn() -> TimeInterval {
        guard let player else { return 0 }
        click = click.leadingIn(by: settings)
        // Every song's own click held before the lead-in is heard.
        holdTheClicks()
        player.settings = click.playing(settings)
        // A fresh bar to count in from, a running click's too.
        latestStart = (player.start(), .leadIn)
        let seconds = settings.leadInSeconds
        leadInEnd?.cancel()
        leadInEnd = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(seconds))
            } catch {
                // Cancelled: a newer lead-in, or this one ended early.
                return
            }
            self?.endLeadIn()
        }
        return seconds
    }

    /// Ends the lead-in under way, early or once over: the click plays by
    /// its own settings again, and stops unless the person has it running.
    func endLeadIn() {
        guard click.isLeadingIn else { return }
        leadInEnd?.cancel()
        leadInEnd = nil
        click = click.leadInEnded()
        if !isRunning { player?.stop() }
        player?.settings = settings
        holdTheClicks()
    }
}

/// The metronome and the songs open beside it, as the click hand-off
/// changes them, one step at a time.
extension MetronomeModel: ClickOwners {
    var metronomeIsRunning: Bool { isRunning }
    var isLeadingIn: Bool { click.isLeadingIn }
    var metronomeIsHeld: Bool { isHeld }

    func handOffSong(_ song: PlayerModel) -> ClickHandOff.Song { song.handOffSong }

    func isClickHeld(_ song: PlayerModel) -> Bool { song.songClick.isHeld }

    func carryOut(_ step: ClickStep<PlayerModel>) {
        switch step {
        case .metronome(let step, let song): carryOut(step, beside: song)
        case .song(let song, let step): song.songClick.carryOut(step)
        }
    }

    private func carryOut(_ step: MetronomeStep, beside song: PlayerModel?) {
        switch step {
        case .start(let tempo):
            if let bpm = startingTempo(tempo, beside: song) { settings.tempoBPM = bpm }
            toggle()
        case .stop: toggle()
        case .hold: isHeld = true
        case .letGo: isHeld = false
        }
    }

    /// The tempo `start` asks the metronome to start at beside `song`;
    /// nil keeps its own. Worked out only to start, as the song's tempo,
    /// once taken, is kept (``TempoFromSong``).
    private func startingTempo(_ start: MetronomeStart, beside song: PlayerModel?) -> Double? {
        switch start {
        case .own: nil
        case .step(let bpm): Double(bpm)
        case .songs:
            song.flatMap { song in
                song.song.tempo.fullSpeedBPM.map {
                    tempoFromSong.tempo(
                        for: song.song.id, playingAt: (Double($0) * song.speed).rounded(),
                        metronomeAt: settings.tempoBPM)
                }
            }
        }
    }
}

/// The session tells the metronome of its steps (``StepClick``).
extension MetronomeModel: StepClick {
    /// Only the count-in of the step's own start or a lead-in: any other
    /// start may come just after a run, whose mark it would take.
    var isCountingIn: Bool { countsInARun(where: \.countsInAStepsRun) }

    /// Whether the click's start playing now counts in, one whose
    /// count-in a run is played after, as `countsIn` says of who started it.
    private func countsInARun(where countsIn: (ClickStarter) -> Bool) -> Bool {
        guard let player, let latestStart, countsIn(latestStart.by) else { return false }
        return player.isCountingIn(since: latestStart.start)
    }

    func sessionStepBegan(tempo: Int?) {
        follow(stepTempo: tempo)
    }

    /// As a step beginning: a gate part moved on to, or the click chosen
    /// in place of the song's tracks, is a new start, so a click the
    /// person stopped starts again at the new tempo.
    func sessionStepTempoChanged(to tempo: Int?) {
        follow(stepTempo: tempo)
    }

    func sessionEnded() {
        follow(stepTempo: nil)
    }
}

/// Someone else chosen stops the click: theirs starts silent, counting
/// their own clean runs.
extension MetronomeModel: PersonSwitchParticipant {
    /// Stops the click as the switch stops everything, and keeps it
    /// stopped: one lent to a sound isn't given back as the sound stops
    /// after. The clean runs counted toward the trainer's next step were
    /// the person's, so the count starts again. Nothing else is theirs.
    func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
        guard stage == .stopping else { return }
        personSwitches += 1
        if isRunning { toggle() }
        owner = owner.takenBack()
        trainer = MetronomeTrainer()
    }
}
