import AudioEngine
import Foundation
import Observation

/// Play's looper: record 1, 2 or 4 bars over a groove or a click, starting
/// on the next bar, then overdub, undo and clear, all on the rig's clock.
@MainActor
@Observable
final class LooperModel {
    /// What the looper keeps time with.
    enum Backing: Hashable {
        case groove(DrumGroove.Style)
        case click
    }

    var backing = Backing.groove(.rock) {
        didSet { sendBacking() }
    }
    var bpm = 90.0 {
        didSet {
            sendControl()
            sendBacking()
        }
    }
    var bars = 2 {
        didSet { sendControl() }
    }
    /// Recording the guitar as heard through the rig; off records it dry.
    var throughRig = true {
        didSet { play.captureLooper(wet: throughRig) }
    }
    private(set) var isOn = false
    private(set) var phase = LoopTrack.Phase.empty
    private(set) var layers = 0
    private(set) var beat = 0

    @ObservationIgnored private let play: PlayModel
    @ObservationIgnored private let offline: Bool
    @ObservationIgnored private var looper: RigLooper?
    @ObservationIgnored private var control = LooperControl()
    @ObservationIgnored private var polling: Task<Void, Never>?
    /// Under UI test there is no engine: a track rendered here keeps time.
    @ObservationIgnored private var offlineTrack: LoopTrack?

    init(play: PlayModel, offline: Bool) {
        self.play = play
        self.offline = offline
        play.rigStopped = { [weak self] in self?.stop() }
    }

    /// Whether the loop can change tempo or length: not once recorded.
    var isEmpty: Bool { phase == .empty && layers == 0 }

    /// Starts the looper (and playing, if it wasn't). A rig that can't
    /// start leaves it off, Play saying why.
    func start() {
        guard !isOn else { return }
        if !play.isPlaying { play.toggle() }
        guard play.isPlaying else { return }
        // On before attaching: a rig whose engine can't start again once
        // rewired stops, and stops the looper with it.
        isOn = true
        let rate = play.outputSampleRate
        if offline {
            offlineTrack = LoopTrack(sampleRate: rate)
        } else {
            let looper = RigLooper(sampleRate: rate)
            self.looper = looper
            play.attach(looper, wet: throughRig)
        }
        guard isOn else { return }
        sendBacking()
        sendControl()
        poll()
    }

    /// Stops the looper, as asked or as the rig stops.
    func stop() {
        guard isOn else { return }
        // Off first: taking the looper out can stop the rig, which stops
        // the looper again.
        isOn = false
        polling?.cancel()
        play.detachLooper()
        looper = nil
        offlineTrack = nil
        phase = .empty
        layers = 0
    }

    /// Records the first loop, or overdubs a layer, from the next bar or
    /// loop start.
    func record() {
        control.record += 1
        sendControl()
    }

    func undo() {
        control.undo += 1
        sendControl()
    }

    func clear() {
        control.clear += 1
        sendControl()
    }

    private func sendControl() {
        control.bpm = bpm
        control.bars = bars
        looper?.control = control
    }

    private func sendBacking() {
        let bar: [Float] =
            switch backing {
            case .groove(let style):
                DrumGroove.samples(style: style, bpm: bpm, sampleRate: play.outputSampleRate)
            case .click: []
            }
        looper?.use(groove: bar)
        offlineTrack?.use(groove: bar)
    }

    /// Follows the looper's state; under UI test, also runs its clock.
    private func poll() {
        polling?.cancel()
        polling = Task { [weak self] in
            var last = Date.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                guard let self else { return }
                if let track = offlineTrack {
                    let frames = Int(Date.now.timeIntervalSince(last) * track.sampleRate)
                    last = .now
                    var silence = [Float](repeating: 0, count: max(frames, 0))
                    silence.withUnsafeMutableBufferPointer { track.render(control, into: $0) }
                    phase = track.phase
                    layers = track.layerCount
                } else if let looper {
                    phase = looper.phase
                    layers = looper.layerCount
                    beat = looper.beat
                }
            }
        }
    }
}
