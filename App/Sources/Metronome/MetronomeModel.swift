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
        didSet { player?.settings = settings }
    }
    private(set) var isRunning = false
    private(set) var beat: Int?
    private(set) var problem: String?
    private let player: MetronomePlayer?
    private var tapper = TapTempo()

    init(offline: Bool = false) {
        do {
            player = try MetronomePlayer(output: offline ? .offline : .speakers)
        } catch {
            player = nil
            problem =
                "The metronome could not reach your speakers or headphones. Check Sound settings, then try again."
        }
    }

    /// The measured delay before a click is heard, for display.
    var latency: Duration? { player?.outputLatency }

    func toggle() {
        guard let player else { return }
        if isRunning { player.stop() } else { player.start() }
        isRunning = player.isRunning
    }

    func tap() {
        if let tempo = tapper.tap(at: ProcessInfo.processInfo.systemUptime) {
            settings.tempoBPM = tempo
        }
    }

    func nudge(_ bpm: Double) {
        settings.tempoBPM = (settings.tempoBPM + bpm).rounded()
    }

    /// Cycles beat `beat` through accent, normal and silent.
    func cycle(beat: Int) {
        let next: BeatEmphasis =
            switch settings.emphasis(ofBeat: beat) {
            case .accent: .normal
            case .normal: .silent
            case .silent: .accent
            }
        settings.setEmphasis(next, ofBeat: beat)
    }

    /// Reads the beat the audio thread last played, for the lights.
    func pollBeat() {
        beat = player?.beat
    }
}
