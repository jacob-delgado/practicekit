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
    /// Stopped, clicking, or unable to play and why. One value, so it is
    /// never running without a sound device.
    enum State: Equatable {
        case stopped
        case running
        case unavailable(String)
    }

    private(set) var state = State.stopped
    private(set) var beat: Int?

    var isRunning: Bool { state == .running }

    /// Why the metronome cannot play, if it cannot.
    var problem: String? {
        if case .unavailable(let problem) = state { problem } else { nil }
    }
    private let player: MetronomePlayer?
    private var tapper = TapTempo()

    init(offline: Bool = false) {
        do {
            player = try MetronomePlayer(output: offline ? .offline : .speakers)
        } catch {
            player = nil
            state = .unavailable(
                "The metronome could not reach your speakers or headphones. Check Sound settings, then try again."
            )
        }
    }

    /// The measured delay before a click is heard, for display.
    var latency: Duration? { player?.outputLatency }

    func toggle() {
        guard let player else { return }
        switch state {
        case .running:
            player.stop()
            state = .stopped
        case .stopped:
            player.start()
            state = .running
        case .unavailable:
            break
        }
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
