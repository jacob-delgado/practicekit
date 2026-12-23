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

    /// What plays the looper and keeps its clock: the rig's engine, or,
    /// under UI test, where there is no engine, a track rendered here.
    private enum BackEnd {
        /// In the rig's engine, which renders it and tells it of each of
        /// the rig's stops.
        case rig(RigLooper)
        /// A track this model renders as it polls, which takes up the
        /// rig's stops itself, `stopsTaken` so far, as the engine's looper
        /// does on its render thread.
        case offline(LoopTrack, stopsTaken: Int)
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
    /// What plays the looper, while it is in the rig.
    @ObservationIgnored private var backEnd: BackEnd?
    @ObservationIgnored private var control = LooperControl()
    @ObservationIgnored private var polling: Task<Void, Never>?
    /// Follows the rig as it plays and stops, while the looper is in it.
    @ObservationIgnored private var following: Task<Void, Never>?

    /// A looper for `play`'s rig, playing in its engine, or, `offline`,
    /// in a track rendered here.
    init(play: PlayModel, offline: Bool) {
        self.play = play
        self.offline = offline
    }

    /// A looper in `play`'s rig with nothing started, on a track rendered
    /// here: for a preview of a pause ``start()`` can't reach offline, as
    /// an offline rig never loses its input.
    static func inRig(of play: PlayModel) -> LooperModel {
        let looper = LooperModel(play: play, offline: true)
        looper.backEnd = .offline(
            LoopTrack(sampleRate: play.outputSampleRate), stopsTaken: play.stops)
        looper.engagement = .engaged(droppedLayer: false, rigStopsSeen: play.stops)
        return looper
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
        backEnd = offline ? .offline(newTrack(), stopsTaken: play.stops) : .rig(attachedLooper())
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

    /// A track for the looper to play in, rendered here as it polls.
    private func newTrack() -> LoopTrack {
        LoopTrack(sampleRate: play.outputSampleRate)
    }

    /// A looper put in the rig's engine, recording as `throughRig` says.
    private func attachedLooper() -> RigLooper {
        let looper = RigLooper(sampleRate: play.outputSampleRate)
        play.attach(looper, wet: throughRig)
        return looper
    }

    /// Takes the looper out of the rig's engine, emptied.
    private func takeOut() {
        following?.cancel()
        following = nil
        polling?.cancel()
        play.detachLooper()
        backEnd = nil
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

    /// Tells the looper what it is asked; a track rendered here is told
    /// as it renders.
    private func sendControl() {
        control.bpm = bpm
        control.bars = bars
        if case .rig(let looper) = backEnd { looper.control = control }
    }

    private func sendBacking() {
        let bar: [Float] =
            switch backing {
            case .groove(let style):
                DrumGroove.samples(style: style, bpm: bpm, sampleRate: play.outputSampleRate)
            case .click: []
            }
        switch backEnd {
        case .rig(let looper): looper.use(groove: bar)
        case .offline(let track, _): track.use(groove: bar)
        case nil: break
        }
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
                if case .offline(let track, let stopsTaken) = backEnd {
                    let seconds = Date.now.timeIntervalSince(last)
                    last = .now
                    render(track, stopsTaken: stopsTaken, for: seconds)
                }
                readLooper()
            }
        }
    }

    /// Renders `seconds` of a track played here, first taking up a rig's
    /// stop it hasn't, `stopsTaken` so far, as the engine's looper does on
    /// its render thread.
    private func render(_ track: LoopTrack, stopsTaken: Int, for seconds: TimeInterval) {
        if play.stops != stopsTaken {
            backEnd = .offline(track, stopsTaken: play.stops)
            track.rigStopped(recordsAsked: control.record)
        }
        // Its clock stops with the rig's at once, before the looper hears
        // the rig stopped and stops polling.
        guard play.isPlaying else { return }
        var silence = [Float](repeating: 0, count: max(Int(seconds * track.sampleRate), 0))
        silence.withUnsafeMutableBufferPointer { track.render(control, into: $0) }
    }

    /// Takes the looper's phase, layers and beat as it last rendered them.
    private func readLooper() {
        switch backEnd {
        case .rig(let looper):
            phase = looper.phase
            layers = looper.layerCount
            beat = looper.beat
        case .offline(let track, _):
            phase = track.phase
            layers = track.layerCount
        case nil: break
        }
    }
}
