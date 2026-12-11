import Accessibility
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

    /// Off; on, in the rig's engine; or paused as the amp went off, its
    /// layers kept for the amp coming back on, the layer armed or being
    /// recorded then left out.
    enum Power: Equatable {
        case off, on
        case paused(droppedLayer: Bool)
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
    private(set) var power = Power.off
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
        play.onRigStop = { [weak self] in self?.pauseWithTheAmp() }
        play.onRigStart = { [weak self] in self?.resumeWithTheAmp() }
    }

    /// Whether it is on, playing or paused.
    var isOn: Bool { power != .off }

    /// Whether the loop can change tempo or length: not once recorded.
    var isEmpty: Bool { phase == .empty && layers == 0 }

    /// Starts the looper (and playing, if it wasn't). A rig that can't
    /// start leaves it off, Play saying why.
    func start() {
        guard power == .off else { return }
        if !play.isPlaying { play.toggle() }
        guard play.isPlaying else { return }
        let rate = play.outputSampleRate
        if offline {
            offlineTrack = LoopTrack(sampleRate: rate)
        } else {
            let looper = RigLooper(sampleRate: rate)
            self.looper = looper
            play.attach(looper, wet: throughRig)
        }
        // A rig whose engine couldn't start again once rewired stopped,
        // Play saying why: with nothing recorded, the looper stays off.
        guard play.isPlaying else { return takeOut() }
        power = .on
        sendBacking()
        sendControl()
        poll()
    }

    /// Stops the looper and empties it, as asked or as Play is left.
    func stop() {
        guard power != .off else { return }
        // Off first: taking the looper out can stop the rig, which would
        // pause the looper.
        power = .off
        takeOut()
    }

    /// Takes the looper out of the rig's engine, emptied.
    private func takeOut() {
        polling?.cancel()
        play.detachLooper()
        looper = nil
        offlineTrack = nil
        phase = .empty
        layers = 0
    }

    /// The amp went off, or lost its input: the loop's clock stops with its
    /// engine, so the looper pauses, keeping its layers, and leaves out the
    /// layer armed or being recorded, which the guitar no longer reaches.
    private func pauseWithTheAmp() {
        guard power == .on else { return }
        polling?.cancel()
        // The engine has stopped, so the looper's own reading is final,
        // where the last poll's can be one poll old: a layer finished or a
        // Record armed since.
        readLooper()
        let isRecording = phase == .armed || phase == .recording
        power = .paused(droppedLayer: isRecording)
        // A Record asked since the last poll is left out too.
        control.recordsDropped = control.record
        sendControl()
        if isRecording { phase = layers > 0 ? .looping : .empty }
        AccessibilityNotification.Announcement(
            isRecording
                ? "Looper paused with the amp. The layer being recorded wasn't kept."
                : "Looper paused with the amp."
        ).post()
    }

    /// The amp came back on: the loop plays on from where it paused.
    private func resumeWithTheAmp() {
        guard case .paused = power else { return }
        power = .on
        poll()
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
                }
                readLooper()
            }
        }
    }

    /// Takes the looper's phase, layers and beat as it last rendered them.
    private func readLooper() {
        if let track = offlineTrack {
            phase = track.phase
            layers = track.layerCount
        } else if let looper {
            phase = looper.phase
            layers = looper.layerCount
            beat = looper.beat
        }
    }
}
