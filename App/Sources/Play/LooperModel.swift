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

    /// Off; on, in the rig's engine; or paused as the rig stopped, and
    /// why, its layers kept for the rig playing again, the layer armed or
    /// being recorded then left out.
    enum Power: Equatable {
        case off, on
        case paused(PauseReason, droppedLayer: Bool)
    }

    /// Why a paused looper waits: what stopped the rig it plays in.
    enum PauseReason: Equatable {
        /// The person turned the amp off, or with the pedal's own sound,
        /// the sound.
        case turnedOff
        /// The rig can't play, for the problem Play's note at its top
        /// says, with what puts it right.
        case cantPlay(InputProblem)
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
        play.onRigChange = { [weak self] in self?.follow($0) }
    }

    /// What Play's top button switches, in its words: "Amp", or "Sound".
    var rigSwitchName: String { play.switchName }

    /// Play's top button's title, for the button beside a pause that does
    /// what it does.
    var rigToggleTitle: String { play.toggleTitle }

    /// Turns the rig on, as Play's top button does while it is off.
    func turnRigOn() {
        guard !play.isPlaying else { return }
        play.toggle()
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

    /// Follows the rig the looper plays in: it pauses as the rig stops,
    /// says why while it can't play, and plays on as it starts.
    private func follow(_ rig: PlayModel.State) {
        switch (power, rig) {
        case (.off, _), (.on, .playing): break
        case (.paused, .playing): resume()
        case (.on, .stopped): pause(because: .turnedOff)
        case (.on, .unavailable(let problem)): pause(because: .cantPlay(problem))
        case (.paused(_, let droppedLayer), .stopped):
            power = .paused(.turnedOff, droppedLayer: droppedLayer)
        case (.paused(_, let droppedLayer), .unavailable(let problem)):
            power = .paused(.cantPlay(problem), droppedLayer: droppedLayer)
        }
    }

    /// The rig stopped for `reason`: the loop's clock stops with its
    /// engine, so the looper pauses, keeping its layers, and leaves out the
    /// layer armed or being recorded, which the guitar no longer reaches.
    private func pause(because reason: PauseReason) {
        polling?.cancel()
        // The engine has stopped, so the looper's own reading is final,
        // where the last poll's can be one poll old: a layer finished or a
        // Record armed since.
        readLooper()
        let isRecording = phase == .armed || phase == .recording
        power = .paused(reason, droppedLayer: isRecording)
        // A Record asked since the last poll is left out too.
        control.recordsDropped = control.record
        sendControl()
        if isRecording { phase = layers > 0 ? .looping : .empty }
        AccessibilityNotification.Announcement(
            reason.announcement(
                droppedLayer: isRecording, layers: layers, switchName: rigSwitchName)
        ).post()
    }

    /// The rig plays again: the loop plays on from where it paused.
    private func resume() {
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
            while true {
                do {
                    try await Task.sleep(for: .milliseconds(50))
                } catch {
                    // Cancelled: whoever cancelled took the last reading,
                    // which one more here would overwrite.
                    return
                }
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
