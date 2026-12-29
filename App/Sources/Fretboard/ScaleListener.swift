import AudioEngine
import Foundation
import Observation
import Theory
import Tuner

/// Plays the scale step's sounds (``StepSound``): the scale after its
/// home's major or minor, a mode's backing chords, a drone on home. While
/// a sound clicks the beat, it is the only click: it borrows the bar's
/// (``MetronomeModel/lend()``), and gives it back when it stops.
@MainActor
@Observable
final class ScaleListener {
    private(set) var sound = StepSound.silent
    private(set) var problem: String?
    @ObservationIgnored private let backing: BackingPlayer
    /// The scale the sound is of.
    @ObservationIgnored private(set) var scale: Hearable?
    /// The tempo the sound playing was rendered at.
    @ObservationIgnored private var tempoBPM = 80.0
    /// The bar's click, which a sound that clicks the beat takes, and
    /// gives back as it stops.
    @ObservationIgnored private weak var click: MetronomeModel?
    /// The person practicing's pitch of A, read as each note sounds.
    @ObservationIgnored private let readPitchOfA: @MainActor () -> PitchOfA

    /// Plays at the A `pitchOfA` reads, silent `offline`.
    init(offline: Bool = false, pitchOfA: @escaping @MainActor () -> PitchOfA) {
        backing = BackingPlayer(silent: offline)
        readPitchOfA = pitchOfA
    }

    /// Changes to `next` for `scale` at the click's tempo, handing the
    /// click over.
    func play(_ next: StepSound, of scale: Hearable, click: MetronomeModel) {
        switch sound.handover(to: next) {
        case .takeClick: click.lend()
        case .giveClickBack: click.giveBack()
        case nil: break
        }
        sound = next
        self.scale = scale
        self.click = click
        render(tempoBPM: click.settings.tempoBPM)
    }

    /// Space over `scale`, a mode: whatever sounds stops; with nothing
    /// sounding, its backing chords start. Played as the checkboxes play,
    /// so they show it.
    func playOrStop(_ scale: Hearable, click: MetronomeModel) {
        play(sound.togglingPlay(), of: scale, click: click)
    }

    /// The person started the bar's click: only the drone plays on under it.
    func barClickStarted() {
        guard sound.clicks else { return }
        sound = sound.underTheBarsClick
        render(tempoBPM: nil)
    }

    /// The tempo changed: a sound that clicks follows it.
    func follow(tempoBPM: Double) {
        if sound.clicks { render(tempoBPM: tempoBPM) }
    }

    /// The backing chord sounding now, while the chords play; polled, as
    /// it changes with the bar.
    func chordNow() -> ModeGuide.BackingChord? {
        guard sound.hasChords, let scale, let frame = backing.framesIntoLoop else { return nil }
        let chords = scale.backing.map {
            ChordLoop.Chord(tonesMIDI: $0.tonesMIDI, bassMIDI: 0, bars: $0.bars)
        }
        return ChordLoop.index(
            atFrame: frame, in: chords, tempoBPM: tempoBPM, sampleRate: backing.rate
        )
        .map { scale.backing[$0] }
    }

    /// Stops as its screen closes, then gives `click` back if a sound
    /// that clicks borrowed it: the click the person had running runs on.
    func stop(givingClickBackTo click: MetronomeModel) {
        silence()
        click.giveBack()
    }

    /// Stops as someone else is chosen, giving no click back: the switch
    /// stops the click too, so a click given back would start again for
    /// the one chosen.
    func stopForSwitch() {
        silence()
    }

    private func silence() {
        backing.stop()
        sound = .silent
    }

    private func render(tempoBPM: Double?) {
        self.tempoBPM = tempoBPM ?? 80
        guard let scale, let samples = samples(of: scale, tempoBPM: self.tempoBPM) else {
            backing.stop()
            return
        }
        do {
            try loop(samples)
            problem = nil
        } catch {
            couldNotReachTheSpeakers()
        }
    }

    /// Loops `samples` through the sound output, which a UI test can make
    /// fail to start.
    private func loop(_ samples: [Float]) throws {
        #if DEBUG
            if UITestLibrary.soundUnavailable { throw BackingPlayer.Failure.noOutput }
        #endif
        try backing.loop(samples)
    }

    /// The sound couldn't reach the speakers: it stops, saying so, and
    /// gives back the click it took, as any sound that stops does.
    private func couldNotReachTheSpeakers() {
        backing.stop()
        if sound.handover(to: .silent) == .giveClickBack { click?.giveBack() }
        sound = .silent
        problem =
            "PracticeKit could not reach your speakers or headphones. Check Sound settings, then try again."
    }

    /// The sound's samples for `scale` at `tempoBPM`, at the person's
    /// pitch of A.
    private func samples(of scale: Hearable, tempoBPM: Double) -> [Float]? {
        let bass = 36 + scale.home.value
        let pitchOfA = readPitchOfA()
        switch sound {
        case .silent:
            return nil
        case .comparison:
            return ScaleDemo.samples(
                scales: scale.heard.map { Self.rising($0, from: scale.home) }, tempoBPM: tempoBPM,
                sampleRate: backing.rate, pitchOfA: pitchOfA)
        case .chords(let drone):
            guard !scale.backing.isEmpty else { return nil }
            let chords = scale.backing.map {
                ChordLoop.Chord(tonesMIDI: $0.tonesMIDI, bassMIDI: bass, bars: $0.bars)
            }
            return ChordLoop.samples(
                chords: chords, tempoBPM: tempoBPM, sampleRate: backing.rate,
                pitchOfA: pitchOfA, droneMIDI: drone ? bass : nil)
        case .alone(let yardstick):
            guard let one = yardstick ? scale.yardstick : scale.line else { return nil }
            return ScaleDemo.samples(
                scales: [Self.rising(one, from: scale.home)], tempoBPM: tempoBPM,
                sampleRate: backing.rate, pitchOfA: pitchOfA)
        case .drone:
            return Drone.samples(
                rootHertz: pitchOfA.hertz(ofMIDI: bass), sampleRate: backing.rate)
        }
    }

    /// `line` from `home` in the guitar's middle octave (C3 to B3) to the
    /// octave above, as MIDI notes.
    private static func rising(_ line: Hearable.Line, from home: PitchClass) -> [Int] {
        let start = 48 + home.value
        return line.intervals.map { start + $0 } + [start + 12]
    }
}
