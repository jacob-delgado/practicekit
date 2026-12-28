@preconcurrency import AVFoundation
import Synchronization

/// The guitar played live through a rig: the audio interface's input, the
/// rig's units, and the output, at the same small buffer as the metronome
/// for low latency. The input's level is measured for the meter.
@MainActor
public final class RigPlayer {
    /// Why the rig could not start or be changed.
    public enum Failure: Error, Equatable {
        /// The guitar can't be heard: no input is connected or allowed, or
        /// the engine refused a connection or couldn't start.
        case noInput
    }

    private let engine: AVAudioEngine
    private let chain = RigChain()
    private let meter = LevelMeter()
    /// The input's format the rig is connected at, and how it plays what
    /// it hears.
    private struct Connection: Equatable {
        let format: AVAudioFormat
        let route: RigChain.Route
    }

    /// How the rig is connected; nil until its first start, and after the
    /// engine refused a change to its connections. Connections keep their
    /// formats as the devices change, so a start at another format, with
    /// another input chosen, or a stereo pedal's sound passed through or
    /// not since, connects anew.
    private var connected: Connection?
    private var devices: DeviceChangeObserver?

    /// The input the guitar comes in on, as Settings chose: the rig plays
    /// it, and its meter and looper hear it, a stereo pedal's two sides
    /// folded to one.
    public private(set) var inputChannel = InputChannel.first

    /// Hears the guitar on `channel` from now on, as Settings chose:
    /// playing, the rig is connected anew at once, as Turn Amp On connects
    /// it, its meter and looper with it; stopped, as it next starts.
    /// Throws ``Failure/noInput``, and stops, when the engine refuses the
    /// change or can't start again; connected anew as it next starts.
    public func listen(on channel: InputChannel) throws {
        guard channel != inputChannel else { return }
        inputChannel = channel
        guard isRunning else { return }
        try rewire {
            try connect(engine.inputNode, at: engine.inputNode.outputFormat(forBus: 0))
        }
    }

    /// Told on the main actor as the sound devices change under the rig
    /// while it plays (an audio interface plugged in or out): it has
    /// stopped, as ``stop()`` stops it, the looper in it told. Nothing
    /// starts it again by itself: on the Mac's own microphone and
    /// speakers, the guitar would howl.
    public var stoppedByDeviceChange: (@MainActor () -> Void)?

    /// The rig played through.
    public var rig = Rig.starters[0] {
        didSet { if !passesThrough { chain.apply(rig) } }
    }

    /// Whether the guitar is heard as it comes in (a hardware modeler's own
    /// sound) instead of through the rig (``passThrough(_:)``).
    public private(set) var passesThrough = false

    /// Hears the guitar as it comes in (a hardware modeler's own sound),
    /// or through the rig. A stereo pedal's two sides, passed through, are
    /// played left and right as they come, and through the rig, folded to
    /// one:
    /// playing, the rig is connected anew at once for the change. Throws
    /// ``Failure/noInput``, and stops, when the engine refuses it or can't
    /// start again; connected anew as it next starts.
    public func passThrough(_ isOn: Bool) throws {
        passesThrough = isOn
        chain.passThrough(isOn, otherwise: rig)
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard isRunning, connected?.route != route(at: format) else { return }
        try rewire { try connect(engine.inputNode, at: format) }
    }

    /// How the rig plays the input chosen, among those `format` holds.
    private func route(at format: AVAudioFormat) -> RigChain.Route {
        RigChain.Route(
            inputChannel, among: Int(format.channelCount), passingThrough: passesThrough)
    }

    /// Whether the guitar is being played through it.
    public private(set) var isRunning = false

    /// A player; nothing is heard until ``start()``.
    public convenience init() {
        self.init(engine: AVAudioEngine())
    }

    /// A player on `engine`: for tests, one in manual rendering mode, which
    /// plays with no sound device.
    package init(engine: AVAudioEngine) {
        self.engine = engine
        devices = DeviceChangeObserver(engine: engine) { [weak self] in
            self?.devicesChanged()
        }
    }

    /// The engine stopped itself as the devices changed: the rig stops
    /// with it, and says so.
    private func devicesChanged() {
        guard isRunning else { return }
        stop()
        stoppedByDeviceChange?()
    }

    /// The input's latest peak level, 0 to 1.
    public var inputLevel: Float { meter.peak }

    /// Whether the input is the Mac's own microphone, where the speakers
    /// would feed back into it: headphones are needed then.
    public var inputIsBuiltIn: Bool {
        AVCaptureDevice.default(for: .audio)?.transportType
            == Int32(kAudioDeviceTransportTypeBuiltIn)
    }

    /// Starts playing the input through the rig. Throws ``Failure/noInput``
    /// when there is no input, the engine refuses a connection or it can't
    /// start.
    public func start() throws {
        guard !isRunning else { return }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else { throw Failure.noInput }
        if Connection(format: format, route: route(at: format)) != connected {
            do { try connect(input, at: format) } catch { throw Failure.noInput }
        } else {
            // Started again with a looper paused in it, as the amp comes back
            // on: the input and the output start apart, so the guitar is
            // placed afresh by when it is played, as after a rewire.
            looper?.restartCapture()
        }
        chain.apply(rig)
        if passesThrough { chain.passThrough(true, otherwise: rig) }
        Self.requestLowLatency(engine)
        // On the devices there are now, before the first block reads it:
        // the output can change, to AirPods or a display, while the
        // input's format doesn't.
        looper?.latencyFrames = latencyFrames()
        do { try engine.start() } catch { throw Failure.noInput }
        isRunning = true
    }

    /// Connects `input` through the rig to the output, with its meter, at
    /// `format`, and the looper in it, if any: at the first start, after
    /// the devices changed to another format, with another input chosen,
    /// and after the engine refused a change. A looper attached before captures from here on. Throws,
    /// left to be connected anew, when the engine refuses.
    private func connect(_ input: AVAudioInputNode, at format: AVAudioFormat) throws {
        connected = nil
        let route = route(at: format)
        try chain.connect(
            from: input, playing: route, to: engine.mainMixerNode, in: engine, format: format)
        // The meter tapped at the format before, if any: one tap a bus.
        input.removeTap(onBus: 0)
        try input.installAudioTap(
            onBus: 0, bufferSize: 512, format: format,
            tapProvider: meter.tap(of: inputChannel))
        // A looper put in as the engine refused it plays from here on.
        if let looperSource {
            try engine.connectToMainMixerIfUnconnected(looperSource, format: nil)
        }
        connected = Connection(format: format, route: route)
        guard looper != nil else { return }
        do {
            try disconnectCapture()
            try connectCapture()
        } catch {
            connected = nil
            throw error
        }
    }

    /// The input's and the output's latency together, in the input's
    /// frames: how late a captured sample is heard.
    private func latencyFrames() -> Int {
        let input = engine.inputNode
        let rate = max(input.outputFormat(forBus: 0).sampleRate, 1)
        return Int(
            ((input.presentationLatency + engine.outputNode.presentationLatency) * rate).rounded())
    }

    /// The looper playing in this engine, if one is attached.
    public private(set) var looper: RigLooper?
    private var looperSource: AVAudioSourceNode?
    private var looperSink: AVAudioSinkNode?
    private var looperTapped = false
    /// Whether the looper records the guitar after the rig: the person's
    /// last choice, kept before anything can refuse it, so a rig wired
    /// anew records as they chose.
    private var looperWet = true

    /// The rate the input runs at, as the devices there are now give it:
    /// a looper records the input's samples one for one, so it is made at
    /// this rate, the engine's mixer converting what it plays.
    public var inputSampleRate: Double {
        engine.inputNode.outputFormat(forBus: 0).sampleRate
    }

    /// Plays `looper` in the rig's engine, on the same clock as the guitar,
    /// recording the guitar after the rig (`wet`) or as it comes in.
    /// Throws ``Failure/noInput``, and stops, when the engine refuses the
    /// looper or the rig was playing and can't start again; the looper
    /// stays in, connected anew as the rig next starts.
    public func attach(_ looper: RigLooper, wet: Bool) throws {
        looperWet = wet
        try detachLooper()
        try rewire {
            let source = looper.sourceNode()
            engine.attach(source)
            looperSource = source
            self.looper = looper
            try engine.connectNode(source, to: engine.mainMixerNode, format: nil)
            try connectCapture()
            looper.latencyFrames = latencyFrames()
        }
    }

    /// Records the guitar after the rig (`wet`) or as it comes in.
    /// Throws ``Failure/noInput``, and stops, when the engine refuses the
    /// change or the rig was playing and can't start again; connected anew
    /// as it next starts.
    public func captureLooper(wet: Bool) throws {
        looperWet = wet
        guard looper != nil else { return }
        try rewire {
            try disconnectCapture()
            try connectCapture()
        }
    }

    /// Stops the looper and takes it out of the engine, telling it its
    /// clock stopped: put in again, it keeps an overdub it was recording
    /// as the rig played, as a hardware looper's Stop does, and leaves out
    /// one armed, or one the rig's stop cut. Out, whatever fails after:
    /// throws ``Failure/noInput``, and stops, when the engine refuses the
    /// guitar back into the rig or the rig was playing and can't start
    /// again.
    public func detachLooper() throws {
        guard let source = looperSource else { return }
        let wasRunning = isRunning
        try rewire {
            let capturedDry = removeCapture()
            engine.detach(source)
            if wasRunning { looper?.takenOut() } else { looper?.rigStopped() }
            looperSource = nil
            looper = nil
            if capturedDry { try reconnectInput() }
        }
    }

    /// Makes `change` to the engine's connections, which it is stopped for,
    /// then starts it again if the rig was playing. A change the engine
    /// refuses, or a start that fails (its sound device gone), leaves the
    /// rig stopped, so it never says it plays while nothing is heard, and
    /// connected anew as it next starts, whatever the change left: it
    /// throws ``Failure/noInput`` then.
    private func rewire(_ change: () throws -> Void) throws {
        let wasRunning = isRunning
        engine.stop()
        do {
            try change()
            if wasRunning { try engine.start() }
        } catch {
            connected = nil
            stop()
            throw Failure.noInput
        }
    }

    /// Connects the looper's capture, after the rig or as the guitar comes
    /// in, as ``looperWet`` says.
    private func connectCapture() throws {
        // Before the first start the rig's units aren't in the engine yet;
        // start() connects the capture then.
        guard let looper, connected != nil else { return }
        looper.restartCapture()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0 else { return }
        if looperWet, let last = chain.units.last {
            // The rig plays one input centered, after the room, on its
            // first side as on its second; a stereo pedal passed through,
            // each side its own, folded to one as the looper records.
            let played: InputChannel = connected?.route == .stereo ? .stereoPair : .first
            try last.installAudioTap(
                onBus: 0, bufferSize: 512, format: nil, tapProvider: looper.tapBlock(of: played))
            looperTapped = true
        } else {
            let sink = looper.sinkNode(of: inputChannel)
            engine.attach(sink)
            // Kept first, so a refused connection is taken out with it.
            looperSink = sink
            try engine.connectNode(
                input,
                to: [
                    AVAudioConnectionPoint(node: chain.entry, bus: 0),
                    AVAudioConnectionPoint(node: sink, bus: 0),
                ], fromBus: 0, format: format)
        }
    }

    /// Takes the looper's capture out, and the input back to the rig
    /// alone. Throws when the engine refuses the input back.
    private func disconnectCapture() throws {
        if removeCapture() { try reconnectInput() }
    }

    /// Takes the looper's capture out of the engine; true when it captured
    /// the input as it comes in, which leaves the input to be connected to
    /// the rig alone again.
    private func removeCapture() -> Bool {
        if looperTapped {
            chain.units.last?.removeTap(onBus: 0)
            looperTapped = false
        }
        guard let sink = looperSink else { return false }
        engine.detach(sink)
        looperSink = nil
        return true
    }

    /// Connects the input to the rig alone, as after a dry capture fanned
    /// it out to the looper too.
    private func reconnectInput() throws {
        let format = engine.inputNode.outputFormat(forBus: 0)
        try engine.connectNode(engine.inputNode, to: chain.entry, format: format)
    }

    /// Stops the input and the rig, and tells the looper in it, if any,
    /// while its clock is stopped: it leaves out the layer the stop cut
    /// before the engine can run again.
    public func stop() {
        engine.stop()
        meter.reset()
        guard isRunning else { return }
        isRunning = false
        looper?.rigStopped()
    }

    private static func requestLowLatency(_ engine: AVAudioEngine) {
        engine.outputNode.withAudioUnit { unit in
            guard let unit = copy unit else { return }
            var frames = MetronomePlayer.lowLatencyFrames
            _ = AudioUnitSetProperty(
                unit, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0, &frames,
                UInt32(MemoryLayout<UInt32>.size))
        }
    }
}

/// The input's peak level, written by the tap's thread and read by the main
/// actor.
private final class LevelMeter: Sendable {
    private let level = Atomic<UInt32>(0)

    var peak: Float { Float(bitPattern: level.load(ordering: .relaxed)) }

    func reset() { level.store(0, ordering: .relaxed) }

    /// The tap: each block's peak, of `channel`.
    func tap(of channel: InputChannel) -> AudioTap {
        { [self] buffer, _ in
            let peak = buffer.withHeard(channel) { heard in
                var peak: Float = 0
                for frame in 0..<heard.frames { peak = max(peak, abs(heard[frame])) }
                return peak
            }
            guard let peak else { return }
            level.store(min(peak, 1).bitPattern, ordering: .relaxed)
        }
    }
}
