import Accessibility
import AudioEngine
import Foundation
import Library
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
    /// Edit › Undo Clear Looper, offered while Play shows (`LooperView`)
    /// and the looper stays off: it keeps what Clear let go.
    @ObservationIgnored let undoClear = UndoOffers()
    /// What the looper says, until the next Start or Record, of a take
    /// or layers that went: in place of its status while on, under Start
    /// Looper while off.
    private(set) var notice: Notice?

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
        case .stopped: .stopped
        case .engaged(let droppedLayer, _):
            switch play.state {
            case .playing: .on
            case .stopped: .paused(.turnedOff, droppedLayer: droppedLayer)
            case .unavailable(let problem), .stoppedByItself(let problem):
                .paused(.cantPlay(problem), droppedLayer: droppedLayer)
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
        guard !isOn else { return nil }
        return play.state.problem
    }

    /// Whether the loop can change tempo or length: not once recorded.
    var isEmpty: Bool { phase == .empty && layers == 0 }

    /// Starts the looper (and playing, if it wasn't), playing on the
    /// layers it kept if it was stopped. A rig that can't start leaves it
    /// as it was, Play saying why.
    func start() {
        guard !isOn else { return }
        // Starting anew, or on what Undo put back: a Clear before stays.
        undoClear.withdraw()
        if !play.isPlaying { play.toggle() }
        guard play.isPlaying else { return sayWhyItCantStart() }
        notice = nil
        backEnd = intoTheRig()
        do {
            try engagement.start(rigPlaying: play.isPlaying, rigStops: play.stops)
        } catch {
            // A rig whose engine couldn't start again once rewired stopped,
            // Play saying why: the looper stays out, as it was.
            leaveTheRig()
            if engagement == .off { empty() }
            return sayWhyItCantStart()
        }
        sendBacking()
        sendControl()
        following = followRig()
        poll()
    }

    /// Stops the looper, as asked, as Play is left or as another backing
    /// starts: out of the rig, it keeps its layers for Start Looper to
    /// play on, as a hardware looper's Stop does, an overdub being
    /// recorded ending there among them; Clear lets them go.
    func stop() {
        guard isOn else { return }
        notice = nil
        leaveTheRig()
        do {
            switch try engagement.stop(at: phase, layers: layers) {
            case .keeps(let kept):
                // The looper takes the stop up as it goes in again; shown
                // as it will be meanwhile.
                layers = kept
                phase = .looping
            case .keepsNothing:
                empty()
            case .cutFirstLoop:
                empty()
                notice = .firstLoopCut
                AccessibilityNotification.Announcement(Notice.firstLoopCut.sentence).post()
            }
        } catch {
            Mistake.report("The looper in the rig refused to stop: \(error)")
        }
    }

    /// Stops the looper and lets its layers go, as someone else comes to
    /// practice: what one person played isn't looped for another.
    func stopAndClear() {
        stop()
        undoClear.withdraw()
        guard case .stopped = engagement else { return }
        do {
            try engagement.clear()
            empty()
        } catch {
            Mistake.report("A stopped looper refused to let its layers go: \(error)")
        }
    }

}

/// What plays the looper: into the rig and out of it, kept or let go.
extension LooperModel {
    /// What plays the looper in the rig: the one it kept as it stopped,
    /// if it runs at the input's rate, or a new one, put in.
    private func intoTheRig() -> BackEnd {
        switch fitToTheInput() {
        case .rig(let looper):
            play.attach(looper, wet: throughRig)
            return .rig(looper)
        case .offline(let track, _):
            return .offline(track, stopsTaken: play.stops)
        }
    }

    /// The looper kept, if it runs at the rate of the input it records,
    /// as the devices there are now give it; otherwise a new one, the
    /// layers kept let go, and said.
    private func fitToTheInput() -> BackEnd {
        let fit = LooperFit(
            looperRate: backEnd?.sampleRate, layers: layers, inputRate: play.inputSampleRate)
        if case .keeps = fit, let backEnd { return backEnd }
        if case .makesAnew(layersLost: true) = fit { layersLostToTheRate() }
        return newBackEnd()
    }

    /// The input runs at another rate now, so the looper's layers would
    /// play off speed and pitch: they go, and the looper says why.
    private func layersLostToTheRate() {
        phase = .empty
        layers = 0
        notice = .layersLostToTheRate
        AccessibilityNotification.Announcement(Notice.layersLostToTheRate.sentence).post()
    }

    /// A looper with nothing recorded, at the input's rate, for the rig's
    /// engine or, offline, rendered here as it polls. Its requests count
    /// from none: a new looper acts on every count it hasn't seen, so one
    /// handed the last looper's would record at once.
    private func newBackEnd() -> BackEnd {
        control = LooperControl()
        let rate = play.inputSampleRate
        return offline
            ? .offline(LoopTrack(sampleRate: rate), stopsTaken: play.stops)
            : .rig(RigLooper(sampleRate: rate))
    }

    /// Takes the looper out of the rig's engine, its clock stopped, and
    /// takes its reading, final now: as it goes in again, it keeps an
    /// overdub it was recording as the rig played, and leaves out one
    /// armed, or one the rig's stop cut.
    private func leaveTheRig() {
        following?.cancel()
        following = nil
        polling?.cancel()
        // The rig's engine tells its looper as it takes it out, as this
        // tells a track played here.
        let rigPlayed = play.isPlaying
        play.detachLooper()
        readLooper()
        if case .offline(let track, _) = backEnd {
            if rigPlayed {
                track.takenOut(recordsAsked: control.record)
            } else {
                track.rigStopped(recordsAsked: control.record)
            }
        }
    }

    /// Says to VoiceOver why Start Looper left the looper off, each time:
    /// shown under the button, which keeps its focus, the reason may not
    /// change from one press to the next, so nothing else is heard.
    private func sayWhyItCantStart() {
        guard let rigProblem else { return }
        let why = rigProblem.sentence(turnOn: turnOn(by: "Start Looper"))
        AccessibilityNotification.Announcement("Looper can't start. \(why)").post()
    }

    /// Lets the looper and its layers go.
    private func empty() {
        backEnd = nil
        phase = .empty
        layers = 0
    }

}

/// The looper following the rig it plays in, as the rig stops and plays.
extension LooperModel {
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
    /// playing again plays it on from the loop's top.
    private func follow(rigStops stops: Int, playing: Bool) {
        // A stopped engine makes the looper's own reading final, where the
        // last poll's can be one poll old: a layer finished or a Record
        // armed since.
        readLooper()
        switch engagement.followRig(stops: stops, playing: playing, at: phase) {
        case .unchanged: break
        case .plays: playOn()
        case .stopped(let droppedLayer, let playsAgain):
            rigStopped(droppedLayer: droppedLayer)
            if playsAgain { playOn() } else { announcePause() }
        }
    }

    /// Plays on in the rig as it plays again, made anew first if the
    /// input it records now runs at another rate.
    private func playOn() {
        let fit = LooperFit(
            looperRate: backEnd?.sampleRate, layers: layers, inputRate: play.inputSampleRate)
        if case .makesAnew = fit {
            play.detachLooper()
            backEnd = intoTheRig()
            sendBacking()
            sendControl()
        }
        poll()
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
        var said = AttributedString(
            reason.announcement(
                droppedLayer: droppedLayer, layers: layers, switchName: play.switchName))
        // Behind Play's word of why the amp stopped, never over it.
        said.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(said).post()
    }

}

/// What the person asks of the looper, and what it is told.
extension LooperModel {
    /// Records the first loop, or overdubs a layer, from the next bar or
    /// loop start.
    func record() {
        notice = nil
        control.record += 1
        sendControl()
    }

    /// Takes the newest layer off, or, during an overdub, armed or
    /// recording, cancels it, as on a hardware looper: said, as the
    /// status line goes back to the loop with no change of count to hear.
    func undo() {
        if phase == .armed || phase == .recording {
            AccessibilityNotification.Announcement("Overdub cancelled.").post()
        }
        control.undo += 1
        sendControl()
    }

    /// Empties the looper: in the rig, from its next block; stopped,
    /// letting the layers it kept go at once, for Edit › Undo Clear
    /// Looper to put back, as a Mac app's Undo does what a confirmation
    /// would.
    func clear() {
        do {
            try engagement.clear()
            let cleared = Cleared(
                backEnd: backEnd, control: control, layers: layers, bpm: bpm, bars: bars,
                backing: backing)
            empty()
            undoClear.offer("Clear Looper") { [weak self] in self?.putBack(cleared) }
        } catch .alreadyOn {
            control.clear += 1
            sendControl()
        } catch {
            Mistake.report("Clear was pressed for a looper with no layers: \(error)")
        }
    }

    /// Edit › Undo Clear Looper: the layers a stopped looper's Clear let
    /// go are kept, stopped, again, at the tempo, length and groove they
    /// were recorded to, which may have changed since; Redo clears them.
    private func putBack(_ cleared: Cleared) {
        do {
            try engagement.undoClear()
        } catch {
            Mistake.report("Undo Clear Looper was offered to a looper with layers: \(error)")
            return
        }
        // Set while nothing plays them, so nothing is sent on.
        backing = cleared.backing
        bpm = cleared.bpm
        bars = cleared.bars
        backEnd = cleared.backEnd
        control = cleared.control
        layers = cleared.layers
        phase = .looping
        notice = nil
        undoClear.offer("Clear Looper") { [weak self] in self?.clear() }
    }

    /// Tells the looper what it is asked; a track rendered here is told
    /// as it renders.
    private func sendControl() {
        control.bpm = bpm
        control.bars = bars
        if case .rig(let looper) = backEnd { looper.control = control }
    }

    /// Hands the looper one bar of the groove, at the looper's own rate,
    /// which it plays inside a bar counted at that rate; empty for a click.
    private func sendBacking() {
        guard let backEnd else { return }
        let bar: [Float] =
            switch backing {
            case .groove(let style):
                DrumGroove.samples(style: style, bpm: bpm, sampleRate: backEnd.sampleRate)
            case .click: []
            }
        switch backEnd {
        case .rig(let looper): looper.use(groove: bar)
        case .offline(let track, _): track.use(groove: bar)
        }
    }

}

/// Reading the looper as it plays; under UI test, running its clock.
extension LooperModel {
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

    /// Off; stopped, out of the rig with its layers kept, an overdub Stop
    /// ended among them; on, in the rig's engine; or paused as the rig
    /// stopped, and why, its layers kept for the rig playing again, the
    /// layer armed or being recorded then left out.
    /// Read from the rig's state and the looper's own
    /// ``LooperEngagement``, never kept apart from them.
    enum Power: Equatable {
        case off, on
        case stopped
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

        /// The rate it runs at: the input's as it was made.
        @MainActor var sampleRate: Double {
            switch self {
            case .rig(let looper): looper.sampleRate
            case .offline(let track, _): track.sampleRate
            }
        }
    }

    /// What a stopped looper's Clear let go, kept for Edit › Undo Clear
    /// Looper: its layers, what plays them and what it was told, and the
    /// tempo, length and groove they were recorded to.
    fileprivate struct Cleared {
        let backEnd: BackEnd?
        let control: LooperControl
        let layers: Int
        let bpm: Double
        let bars: Int
        let backing: Backing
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

/// Loopers in states a preview can't wait for, each on a track rendered
/// here, as offline.
extension LooperModel {
    /// A looper in `play`'s rig, `layers` kept, on a track rendered here,
    /// the layer being recorded as the rig stopped `leftOut` or not: for
    /// a preview of a pause ``start()`` can't reach offline, as an offline
    /// rig never loses its input.
    static func inRig(of play: PlayModel, layers: Int = 0, leftOut: Bool = false) -> LooperModel {
        let looper = LooperModel(play: play, offline: true)
        looper.backEnd = .offline(looper.track(withLayers: layers), stopsTaken: play.stops)
        looper.engagement = .engaged(droppedLayer: leftOut, rigStopsSeen: play.stops)
        looper.readLooper()
        return looper
    }

    /// A looper stopped with `layers` kept, on a track rendered here.
    static func stopped(in play: PlayModel, layers: Int) -> LooperModel {
        let looper = LooperModel(play: play, offline: true)
        looper.backEnd = .offline(looper.track(withLayers: layers), stopsTaken: play.stops)
        looper.engagement = .stopped
        looper.readLooper()
        return looper
    }

    /// A looper playing in `play`'s rig, on a track rendered here, with
    /// `layers` kept and half a bar played on: looping, or, asked to
    /// record, waiting for the bar or the loop's top (`.armed`), or a bar
    /// on, recording (`.recording`).
    static func playing(in play: PlayModel, layers: Int, at phase: LoopTrack.Phase) -> LooperModel {
        if !play.isPlaying { play.toggle() }
        let looper = LooperModel(play: play, offline: true)
        let track = looper.track(withLayers: layers)
        let bar = LoopTrack.framesPerBar(bpm: looper.bpm, sampleRate: track.sampleRate)
        looper.renderSilence(bar / 2, on: track)
        if phase == .armed || phase == .recording {
            looper.control.record += 1
            looper.renderSilence(64, on: track)
        }
        if phase == .recording { looper.renderSilence(bar, on: track) }
        looper.backEnd = .offline(track, stopsTaken: play.stops)
        looper.engagement = .engaged(droppedLayer: false, rigStopsSeen: play.stops)
        looper.readLooper()
        return looper
    }

    /// A looper off, Stop having cut its first loop short, saying so.
    static func firstLoopCut(in play: PlayModel) -> LooperModel {
        let looper = LooperModel(play: play, offline: true)
        looper.notice = .firstLoopCut
        return looper
    }

    /// A track, Length one bar, with `layers` one-bar layers of silence
    /// recorded: for a preview, which can't wait for them to be played.
    private func track(withLayers layers: Int) -> LoopTrack {
        bars = 1
        let track = LoopTrack(sampleRate: play.inputSampleRate)
        let bar = LoopTrack.framesPerBar(bpm: bpm, sampleRate: track.sampleRate)
        for _ in 0..<layers {
            control.record += 1
            // On the next bar, then a bar long, a bar to a block.
            for _ in 0..<2 { renderSilence(bar, on: track) }
        }
        return track
    }

    /// Plays `frames` of silence on `track`, as asked now.
    private func renderSilence(_ frames: Int, on track: LoopTrack) {
        var silence = [Float](repeating: 0, count: frames)
        silence.withUnsafeMutableBufferPointer { track.render(control, into: $0) }
    }
}
