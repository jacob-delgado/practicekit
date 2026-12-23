import Accessibility
import AudioEngine
import Foundation
import Observation

/// Play's looper: record 1, 2 or 4 bars over a groove or a click, starting
/// on the next bar, then overdub, undo and clear, all on the rig's clock.
@MainActor
@Observable
final class LooperModel {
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
    /// What plays the looper: in the rig, or kept, with its layers, while
    /// it is stopped; none while it is off.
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

    isolated deinit {
        following?.cancel()
    }

    /// Off, stopped, on or paused, and why: in the rig, it plays while
    /// the rig plays and waits while it doesn't, as the rig's state says.
    var power: Power {
        switch engagement {
        case .off: .off
        case .stopped(let droppedLayer): .stopped(droppedLayer: droppedLayer)
        case .engaged(let droppedLayer, _):
            switch play.state {
            case .playing: .on
            case .stopped: .paused(.turnedOff, droppedLayer: droppedLayer)
            case .unavailable(let problem): .paused(.cantPlay(problem), droppedLayer: droppedLayer)
            }
        }
    }

    /// Play's top button as it reads while the rig is off, for the
    /// button beside a pause that does what it does.
    var rigTurnOn: InputProblem.TurnOn { play.turnOn(by: play.toggleTitle) }

    /// The way to turn the rig on by `title`'s button: "Start Looper".
    func turnOn(by title: String) -> InputProblem.TurnOn { play.turnOn(by: title) }

    /// Turns the rig on, as Play's top button does while it is off.
    func turnRigOn() {
        guard !play.isPlaying else { return }
        play.toggle()
    }

    /// How many times the rig couldn't start, from the pause's button,
    /// Play's or Space, for the pause's note to take VoiceOver's focus
    /// each time.
    var rigStartsRefused: Int { play.startsRefused }

    /// Whether it is in the rig, playing or paused.
    var isOn: Bool { engagement.isOn }

    /// What keeps the rig from playing while the looper is out of it,
    /// which Start Looper, turning the rig on, meets; nil while it can
    /// play, or the looper is in it, its pause saying why.
    var rigProblem: InputProblem? {
        guard !isOn, case .unavailable(let problem) = play.state else { return nil }
        return problem
    }

    /// Whether the loop can change tempo or length: not once recorded.
    var isEmpty: Bool { phase == .empty && layers == 0 }

    /// Starts the looper (and playing, if it wasn't), playing on the
    /// layers it kept if it was stopped. A rig that can't start leaves it
    /// as it was, Play saying why.
    func start() {
        guard !isOn else { return }
        if !play.isPlaying { play.toggle() }
        guard play.isPlaying else { return }
        backEnd = intoTheRig()
        do {
            try engagement.start(rigPlaying: play.isPlaying, rigStops: play.stops)
        } catch {
            // A rig whose engine couldn't start again once rewired stopped,
            // Play saying why: the looper stays out, as it was.
            leaveTheRig()
            return settleOutOfTheRig()
        }
        sendBacking()
        sendControl()
        following = followRig()
        poll()
    }

    /// Stops the looper, as asked, as Play is left or as another backing
    /// starts: out of the rig, it keeps its layers for Start Looper to
    /// play on, as a hardware looper's Stop does, leaving out the one
    /// armed or being recorded; Clear lets them go.
    func stop() {
        guard isOn else { return }
        leaveTheRig()
        do {
            try engagement.stop(at: phase, layers: layers)
        } catch {
            Mistake.report("The looper in the rig refused to stop: \(error)")
        }
        settleOutOfTheRig()
    }

    /// Stops the looper and lets its layers go, as someone else comes to
    /// practice: what one person played isn't looped for another.
    func stopAndClear() {
        stop()
        guard case .stopped = engagement else { return }
        clear()
    }

    /// What plays the looper in the rig: the one it kept as it stopped,
    /// or a new one, put in.
    private func intoTheRig() -> BackEnd {
        switch backEnd ?? newBackEnd() {
        case .rig(let looper):
            play.attach(looper, wet: throughRig)
            return .rig(looper)
        case .offline(let track, _):
            return .offline(track, stopsTaken: play.stops)
        }
    }

    /// A looper with nothing recorded, for the rig's engine or, offline,
    /// rendered here as it polls. Its requests count from none: a new
    /// looper acts on every count it hasn't seen, so one handed the last
    /// looper's would record at once.
    private func newBackEnd() -> BackEnd {
        control = LooperControl()
        let rate = play.outputSampleRate
        return offline
            ? .offline(LoopTrack(sampleRate: rate), stopsTaken: play.stops)
            : .rig(RigLooper(sampleRate: rate))
    }

    /// Takes the looper out of the rig's engine, its clock stopped, and
    /// takes its reading, final now: a layer armed or being recorded is
    /// left out as it goes in again.
    private func leaveTheRig() {
        following?.cancel()
        following = nil
        polling?.cancel()
        // The rig's engine tells its looper as it takes it out.
        play.detachLooper()
        readLooper()
        if case .offline(let track, _) = backEnd {
            track.rigStopped(recordsAsked: control.record)
        }
    }

    /// Out of the rig: stopped, it shows the layers it keeps, the one
    /// Stop cut left out; off, it is emptied.
    private func settleOutOfTheRig() {
        switch engagement {
        case .stopped(let droppedLayer): if droppedLayer { phase = .looping }
        case .off: empty()
        case .engaged: break
        }
    }

    /// Lets the looper and its layers go.
    private func empty() {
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
                droppedLayer: droppedLayer, layers: layers, switchName: play.switchName)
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

    /// Empties the looper: in the rig, from its next block; stopped,
    /// letting the layers it kept go at once.
    func clear() {
        do {
            try engagement.clear()
            empty()
        } catch .alreadyOn {
            control.clear += 1
            sendControl()
        } catch {
            Mistake.report("Clear was pressed for a looper with no layers: \(error)")
        }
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
                let before = reading
                readLooper()
                if let news = LooperNews(from: before, to: reading) { say(news) }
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

    /// The looper as last read.
    private var reading: LooperReading { LooperReading(phase: phase, layers: layers) }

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

/// The looper's modes, and what it keeps time with.
extension LooperModel {
    /// What the looper keeps time with.
    enum Backing: Hashable {
        case groove(DrumGroove.Style)
        case click
    }

    /// Off; stopped, out of the rig with its layers kept, the layer armed
    /// or being recorded as it stopped left out; on, in the rig's engine;
    /// or paused as the rig stopped, and why, its layers kept for the rig
    /// playing again, the layer armed or being recorded then left out.
    /// Read from the rig's state and the looper's own
    /// ``LooperEngagement``, never kept apart from them.
    enum Power: Equatable {
        case off, on
        case stopped(droppedLayer: Bool)
        case paused(PauseReason, droppedLayer: Bool)
    }

    /// What plays the looper and keeps its clock: the rig's engine, or,
    /// under UI test, where there is no engine, a track rendered here.
    fileprivate enum BackEnd {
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
}

/// What the looper says of itself: its status line, and the changes
/// VoiceOver is told.
extension LooperModel {
    /// What it is doing while on, in its status line: "Recording…".
    var status: String {
        switch phase {
        case .empty: "Ready: Record starts on the next bar."
        case .armed: "Waiting for the next bar…"
        case .recording: "Recording…"
        case .looping: Self.looping(bars: bars, layers: layers)
        }
    }

    /// "Looping 1 bar, 2 layers."
    fileprivate static func looping(bars: Int, layers: Int) -> String {
        "Looping \(bars) bar\(bars == 1 ? "" : "s"), \(layers) layer\(layers == 1 ? "" : "s")."
    }

    /// Tells VoiceOver what the status line now shows, as a sighted
    /// person sees it change: timing is the whole point, and the person
    /// is playing, not reading.
    fileprivate func say(_ news: LooperNews) {
        let words =
            switch news {
            case .recording: "Recording"
            case .looping(let layers): Self.looping(bars: bars, layers: layers)
            }
        AccessibilityNotification.Announcement(words).post()
    }
}

/// Loopers in states a preview can't wait for, each on a track rendered
/// here, as offline.
extension LooperModel {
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

    /// A looper stopped with `layers` one-bar layers of silence kept, on a
    /// track rendered here: for a preview, which can't wait for them to
    /// be played.
    static func stopped(in play: PlayModel, layers: Int) -> LooperModel {
        let looper = LooperModel(play: play, offline: true)
        looper.bars = 1
        let track = LoopTrack(sampleRate: play.outputSampleRate)
        let bar = LoopTrack.framesPerBar(bpm: looper.bpm, sampleRate: track.sampleRate)
        var silence = [Float](repeating: 0, count: bar)
        for _ in 0..<layers {
            looper.control.record += 1
            // On the next bar, then a bar long.
            for _ in 0..<2 {
                silence.withUnsafeMutableBufferPointer { track.render(looper.control, into: $0) }
            }
        }
        looper.backEnd = .offline(track, stopsTaken: play.stops)
        looper.engagement = .stopped(droppedLayer: false)
        looper.readLooper()
        return looper
    }
}
