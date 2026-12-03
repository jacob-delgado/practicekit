import AudioEngine
import Foundation
import Observation
import Theory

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
        case groove = "Drum Groove"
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
    private(set) var isPlaying = false
    private(set) var problem: String?
    @ObservationIgnored private let backing: BackingPlayer

    static let bpmRange = 40.0...220.0

    init(offline: Bool = false) {
        backing = BackingPlayer(silent: offline)
        backing.volume = volume
    }

    /// The drone's root in the guitar's low octave (C2 to B2, 65 to 123 Hz).
    var droneHertz: Double {
        440 * pow(2, Double(36 + droneKey.value - 69) / 12)
    }

    func toggle() {
        if isPlaying { stop() } else { start() }
    }

    func stop() {
        backing.stop()
        isPlaying = false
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
            try backing.loop(samples)
            isPlaying = true
            problem = nil
        } catch {
            isPlaying = false
            problem =
                "PracticeKit could not reach your speakers or headphones. Check Sound settings, then try again."
        }
    }

    private func restartIfPlaying() {
        if isPlaying { start() }
    }
}
