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
    /// being recorded then left out. Read from the rig's state and the
    /// looper's own ``LooperEngagement``, never kept apart from them.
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
    /// Whether the looper is in the rig, and what the rig's last stop left
    /// out; whether it plays or waits is the rig's to say.
    private(set) var engagement = LooperEngagement.off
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
    /// The rig's stops the offline track has taken up, as the engine's
    /// looper takes them up on its render thread.
    @ObservationIgnored private var offlineStopsTaken = 0
    /// Follows the rig as it plays and stops, while the looper is in it.
    @ObservationIgnored private var following: Task<Void, Never>?

    /// A looper for `play`'s rig; `engagement` other than off shows it in
    /// the rig with nothing started, for previews.
    init(play: PlayModel, offline: Bool, engagement: LooperEngagement = .off) {
        self.play = play
        self.offline = offline
        self.engagement = engagement
    }

    isolated deinit {
        following?.cancel()
    }

    /// Off, on or paused, and why: in the rig, it plays while the rig
    /// plays and waits while it doesn't, as the rig's state says.
    var power: Power {
        guard case .engaged(let droppedLayer, _) = engagement else { return .off }
        return switch play.state {
        case .playing: .on
        case .stopped: .paused(.turnedOff, droppedLayer: droppedLayer)
        case .unavailable(let problem): .paused(.cantPlay(problem), droppedLayer: droppedLayer)
        }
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
    var isOn: Bool { engagement.isOn }

    /// Whether the loop can change tempo or length: not once recorded.
    var isEmpty: Bool { phase == .empty && layers == 0 }

    /// Starts the looper (and playing, if it wasn't). A rig that can't
    /// start leaves it off, Play saying why.
    func start() {
        guard !isOn else { return }
        if !play.isPlaying { play.toggle() }
        guard play.isPlaying else { return }
        let rate = play.outputSampleRate
        if offline {
            offlineTrack = LoopTrack(sampleRate: rate)
            offlineStopsTaken = play.stops
        } else {
            let looper = RigLooper(sampleRate: rate)
            self.looper = looper
            play.attach(looper, wet: throughRig)
        }
        do {
            try engagement.start(rigPlaying: play.isPlaying, rigStops: play.stops)
        } catch {
            // A rig whose engine couldn't start again once rewired stopped,
            // Play saying why: with nothing recorded, the looper stays off.
            return takeOut()
        }
        sendBacking()
        sendControl()
        following = followRig()
        poll()
    }

    /// Stops the looper and empties it, as asked or as Play is left.
    func stop() {
        do {
            try engagement.stop()
        } catch {
            // Off already: nothing in the rig to take out.
            return
        }
        takeOut()
    }

    /// Takes the looper out of the rig's engine, emptied.
    private func takeOut() {
        following?.cancel()
        following = nil
        polling?.cancel()
        play.detachLooper()
        looper = nil
        offlineTrack = nil
        phase = .empty
        layers = 0
    }

    /// Follows the rig the looper plays in, as its playing changes, from
    /// the looper going in until it comes out: the looper pauses as it
    /// stops and plays on as it starts. Observed, not told: the rig changes
    /// on its own (Play's button, a pedal, its input lost) and while the
    /// looper takes itself in or out, and the looper reads whether it is on
    /// from the rig, so either can change first.
    private func followRig() -> Task<Void, Never> {
        let play = play
        return Task { [weak self, weak play] in
            let rig = Observations { [weak play] in
                (stops: play?.stops ?? 0, playing: play?.isPlaying ?? false)
            }
            for await seen in rig {
                guard let self else { return }
                follow(rigStops: seen.stops, playing: seen.playing)
            }
        }
    }

    /// The rig as the looper looks at it, stopped `stops` times so far and
    /// playing or not: a stop not seen yet pauses the looper, keeping its
    /// layers and leaving out the one armed or being recorded, and the rig
    /// playing again plays it on from where it waited.
    private func follow(rigStops stops: Int, playing: Bool) {
        // A stopped engine makes the looper's own reading final, where the
        // last poll's can be one poll old: a layer finished or a Record
        // armed since.
        readLooper()
        switch engagement.followRig(stops: stops, playing: playing, at: phase) {
        case .unchanged: break
        case .plays: poll()
        case .stopped(let droppedLayer, let playsAgain):
            rigStopped(droppedLayer: droppedLayer)
            if playsAgain { poll() } else { announcePause() }
        }
    }

    /// The rig stopped: the loop's clock stopped with its engine, so
    /// polling stops. The rig told the looper as it stopped, which leaves
    /// out the layer armed or being recorded on its first block after the
    /// engine runs again; shown left out meanwhile.
    private func rigStopped(droppedLayer: Bool) {
        polling?.cancel()
        if droppedLayer { phase = layers > 0 ? .looping : .empty }
    }

    /// Says the looper paused, and what it left out, as the rig's state
    /// says why.
    private func announcePause() {
        guard case .paused(let reason, let droppedLayer) = power else { return }
        AccessibilityNotification.Announcement(
            reason.announcement(
                droppedLayer: droppedLayer, layers: layers, switchName: rigSwitchName)
        ).post()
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
                    // As the engine's looper does on its render thread.
                    if play.stops != offlineStopsTaken {
                        offlineStopsTaken = play.stops
                        track.rigStopped(recordsAsked: control.record)
                    }
                    // Its clock stops with the rig's at once, before the
                    // looper hears the rig stopped and stops polling.
                    if play.isPlaying {
                        var silence = [Float](repeating: 0, count: max(frames, 0))
                        silence.withUnsafeMutableBufferPointer { track.render(control, into: $0) }
                    }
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
