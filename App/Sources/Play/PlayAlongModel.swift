import AudioEngine
import Foundation
import Observation
import Theory
import Tuner

/// What to play along with on Play (docs/design.md, *Play*): nothing, the
/// metronome (its own window), a drone in a key, or a drum groove. The drone
/// and groove are rendered once per change and looped by the engine.
@MainActor
@Observable
final class PlayAlongModel {
    enum Choice: String, CaseIterable, Identifiable {
        case nothing = "Nothing"
        case metronome = "Metronome"
        case drone = "Drone"
        case groove = "Groove"
        case song = "Song"

        var id: Self { self }
    }

    var choice = Choice.nothing {
        didSet { if choice != oldValue { stop() } }
    }
    /// The drone's key; E, the guitar's lowest open string, to start.
    var droneKey = PitchClass(4) {
        didSet { restartIfPlaying() }
    }
    var grooveStyle = DrumGroove.Style.rock {
        didSet { restartIfPlaying() }
    }
    var grooveBPM = 90.0 {
        didSet { restartIfPlaying() }
    }
    var volume: Float = 0.7 {
        didSet { backing.volume = volume }
    }
    /// Playing, stopped, or unable to start.
    private(set) var state = PlayAlongState.stopped
    @ObservationIgnored private let backing: BackingPlayer
    /// The person practicing's pitch of A, read as each note sounds.
    @ObservationIgnored private let readPitchOfA: @MainActor () -> PitchOfA

    static let bpmRange = 40.0...220.0

    /// What plays along, at the A `pitchOfA` reads, silent `offline`;
    /// `choice` and `state` other than nothing and stopped show it so
    /// with nothing started, for previews.
    init(
        offline: Bool = false, pitchOfA: @escaping @MainActor () -> PitchOfA,
        choice: Choice = .nothing, state: PlayAlongState = .stopped
    ) {
        backing = BackingPlayer(silent: offline)
        readPitchOfA = pitchOfA
        backing.volume = volume
        self.choice = choice
        self.state = state
    }

    var isPlaying: Bool { state == .playing }

    /// Why it isn't playing, and what to do, if its last start failed.
    var problem: String? {
        guard state == .couldNotStart else { return nil }
        return
            "PracticeKit could not reach your speakers or headphones. Check Sound settings, then try again."
    }

    /// The drone's root, in the octave from C2, around the guitar's lowest
    /// notes (about 65 to 123 Hz at A = 440 Hz), at the person's pitch of A.
    var droneHertz: Double {
        readPitchOfA().hertz(ofMIDI: 36 + droneKey.value)
    }

    func toggle() {
        if isPlaying { stop() } else { start() }
    }

    /// Stops, as asked, as another choice is made or as Play is left: a
    /// start that failed is no longer said, as it was another choice's, or
    /// the person moved on from it.
    func stop() {
        backing.stop()
        state = .stopped
    }

    private func start() {
        let samples: [Float]
        switch choice {
        case .nothing, .metronome, .song: return
        case .drone:
            samples = Drone.samples(rootHertz: droneHertz, sampleRate: backing.rate)
        case .groove:
            samples = DrumGroove.samples(
                style: grooveStyle, bpm: grooveBPM, sampleRate: backing.rate)
        }
        do {
            try loop(samples)
            state = .playing
        } catch {
            state = .couldNotStart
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

    private func restartIfPlaying() {
        if isPlaying { start() }
    }
}
