import AudioEngine
import Foundation
import Metronome
import Observation

/// The metronome window's state: the settings, start and stop, tap tempo,
/// and the beat lights.
@MainActor
@Observable
final class MetronomeModel {
    var settings = MetronomeSettings() {
        didSet {
            // A lead-in keeps its own until it ends, so it lasts as long as
            // what it counts in was promised.
            if leadInSettings == nil { player?.settings = settings }
            if settings.sound == .spoken { prepareSpokenCount() }
        }
    }
    /// Stopped, clicking, or counting something in.
    private(set) var click = ClickState.stopped {
        didSet { holdTheClicks() }
    }
    private(set) var beat: Int?
    /// The settings a lead-in under way counts by, until it ends; nil
    /// with none under way.
    private(set) var leadInSettings: MetronomeSettings?

    /// Whether the person has the click running.
    var isRunning: Bool { click.isRunning }
    /// The songs open, a window each, in the order they opened: the view
    /// that shows each says so as it opens and closes (``open(_:)``,
    /// ``close(_:)``).
    private var songs = SongsBeside<PlayerModel>() {
        didSet { holdTheClicks() }
    }
    /// The song open last, whose own click is the click while it has
    /// found beats. ⌘K, the Metronome window, a step and a sound all read
    /// this one; the bar reads the song in its own window.
    var songBeside: PlayerModel? { songs.last }
    /// Which song's own click is heard while several are on, each in its
    /// own window (``holdTheClicks()``).
    @ObservationIgnored private var ownClickHeard = OwnClickHeard<PlayerModel>()
    /// The tempo of the session's step, while it has one of its own: the
    /// click is the step's then (``ClickHandOff/stepsClick(bpm:isRunning:)``).
    private(set) var stepTempoBPM: Int? {
        didSet { holdTheClicks() }
    }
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
                player.start()
            }
        }
    }

    /// Why the metronome cannot play, if it cannot: no sound device, so it
    /// never runs.
    let problem: String?
    /// The speed trainer's count of clean runs in a row.
    private(set) var trainer = MetronomeTrainer()
    /// Whether Clean and Miss count now: the speed trainer is on and the
    /// metronome is clicking.
    var canRecordRun: Bool { isRunning && settings.trainerStepBPM > 0 }

    private let player: MetronomePlayer?
    private var tapper = TapTempo()
    @ObservationIgnored private var isPreparingWords = false

    init(offline: Bool = false) {
        do {
            player = try MetronomePlayer(output: offline ? .offline : .speakers)
            problem = nil
        } catch {
            player = nil
            problem =
                "The metronome could not reach your speakers or headphones. Check Sound settings, then try again."
        }
    }

    /// The measured delay before a click is heard, for display.
    var latency: Duration? { player?.outputLatency }

    /// A clean run: after enough in a row, the trainer steps the tempo up.
    func clean() {
        guard canRecordRun else { return }
        trainer.clean(&settings)
    }

    /// A run with a mistake: the tempo holds and the count starts again.
    func miss() {
        guard canRecordRun else { return }
        trainer.miss()
    }

    /// Starts the click beside `song`, the song in the window it was
    /// started from, if any: a song in another window starting to play
    /// leaves it running (``SongsBeside/takesTheClick(_:)``).
    func start(beside song: PlayerModel?) {
        guard !isRunning else { return }
        songs.metronomeStarted(beside: song)
        toggle()
    }

    /// Starts or stops the click; during a lead-in, whether it clicks on
    /// after it, the lead-in counting on undisturbed. A click lent out
    /// (``lend()``) is the person's again.
    func toggle() {
        guard let player else { return }
        isLent = false
        click = click.toggled()
        switch click {
        case .running:
            player.settings = settings
            if !isHeld { player.start() }
        case .stopped: player.stop()
        case .leadingIn: player.settings = click.playing(leadInSettings ?? settings)
        }
    }

    /// Which click a session step started, so leaving it stops that one,
    /// never one the person started themselves.
    @ObservationIgnored private var startedForStep = ClickHandOff.StepClick.none
    /// Whether a sound that clicks the beat itself has the click, to give
    /// back when it stops.
    @ObservationIgnored private var isLent = false

    /// Stops a running click for a sound that clicks the beat itself, which
    /// ``giveBack()`` starts again.
    func lend() {
        guard isRunning else { return }
        toggle()
        isLent = true
    }

    /// Starts the click a sound had (``lend()``), unless it has been the
    /// person's or the step's to stop since: the song's own, if a song
    /// with found beats is open by now (``ClickHandOff/clickAskedFor()``).
    func giveBack() {
        guard isLent else { return }
        isLent = false
        Click(metronome: self).askForTheClick()
    }
    /// The clicks a beat the steps set aside, to give back.
    @ObservationIgnored private var stepTime = StepTime()

    /// Keeps time for a session step: a step with a tempo of its own has
    /// the click, starting the metronome at its tempo, once a beat, and
    /// holding a song's own click silent meanwhile, never turning it on or
    /// off; leaving it stops a click the step started, never one the
    /// person started themselves, and gives back the clicks a beat they
    /// chose.
    func follow(stepTempo: Int?) {
        stepTime.follow(stepTempo, in: &settings)
        guard stepTempo != nil else {
            // While the step's tempo is still known, so a click it held
            // silent stops unheard.
            endStepClick()
            stepTempoBPM = nil
            // A song playing on its beats keeps its own click.
            for song in songs.all where song.isPlaying && songs.takesTheClick(song) {
                Click(metronome: self, focused: song).songStartedPlaying()
            }
            return
        }
        stepTempoBPM = stepTempo
        let started = Click(metronome: self).stepBegan()
        // A later step keeps what an earlier one started, to stop it.
        if started != .none { startedForStep = started }
    }

    /// Stops the click the step started; the step's click, even lent out,
    /// ends with the step.
    private func endStepClick() {
        guard startedForStep != .none else { return }
        Click(metronome: self).stepEnded(started: startedForStep)
        isLent = false
        startedForStep = .none
    }

    /// The view showing `song` opened it: its own click is the click
    /// beside the metronome, and takes over from it in the same call as
    /// the song starts playing on its found beats
    /// (``ClickHandOff/songStartedPlaying()``), so the metronome stops as
    /// the song starts and the click never switches a beat into it.
    func open(_ song: PlayerModel) {
        songs.open(song)
        song.onPlaysOnItsBeats = { [weak self, weak song] in
            guard let self, let song else { return }
            if songs.takesTheClick(song) {
                Click(metronome: self, focused: song).songStartedPlaying()
            }
            holdTheClicks()
        }
        // A step's click held silent as the song played comes back.
        song.onPaused = { [weak self] in self?.holdTheClicks() }
    }

    /// The view showing `song` closes it: no click follows it any more,
    /// the song opened before it is beside the metronome if it was, and
    /// its click played on while paused stops, so none is heard from a
    /// song no window shows.
    func close(_ song: PlayerModel) {
        song.onPlaysOnItsBeats = nil
        song.onPaused = nil
        song.stopClickWhilePaused()
        songs.close(song)
        song.isClickHeld = false
    }

    /// Holds the song's own click silent, unsaved, while the hand-off says
    /// so (``ClickHandOff/holdsTheSongsOwnClick``), through a lead-in,
    /// which counts alone, and while another song's own click is heard,
    /// the one that came on last (``OwnClickHeard``); and the metronome
    /// while the song plays on its beats in a step
    /// (``ClickHandOff/holdsTheMetronome``), though never through a
    /// lead-in.
    func holdTheClicks() {
        // Every song open, whichever window is in front.
        let handOffs = songs.all.map { ($0, Click(metronome: self, focused: $0).handOff) }
        let ownClickOn = handOffs.filter { $0.1.showsTheSongsClick && $0.1.isClicking }
        let heard = ownClickHeard.choose(among: ownClickOn.map(\.0))
        var holdsTheMetronome = false
        for (song, handOff) in handOffs {
            let heldForAnother = ownClickOn.contains { $0.0 === song } && song !== heard
            let holds = handOff.holdsTheSongsOwnClick || click.isLeadingIn || heldForAnother
            if song.isClickHeld != holds { song.isClickHeld = holds }
            holdsTheMetronome = holdsTheMetronome || handOff.holdsTheMetronome
        }
        isHeld = holdsTheMetronome && !click.isLeadingIn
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

    /// Ends the lead-in under way once it is over.
    @ObservationIgnored private var leadInEnd: Task<Void, Never>?

    /// Counts in something that starts on the bar after it, as the click
    /// counts itself in (``MetronomeSettings/leadInBars``), from the first
    /// beat of a bar: a click running goes on after it; otherwise the
    /// clicks stop with it. Returns how many seconds it lasts; none when
    /// the click can't play.
    func leadIn() -> TimeInterval {
        guard let player else { return 0 }
        leadInSettings = settings
        click = click.leadingIn()
        player.settings = click.playing(settings)
        // A fresh bar to count in from, a running click's too.
        player.start()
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
        guard let leadInEnd else { return }
        leadInEnd.cancel()
        self.leadInEnd = nil
        leadInSettings = nil
        click = click.leadInEnded()
        if !isRunning { player?.stop() }
        player?.settings = settings
    }
}
