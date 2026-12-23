@preconcurrency import AVFoundation
import Synchronization

/// The guitar played live through a rig: the audio interface's input, the
/// rig's units, and the output, at the same small buffer as the metronome
/// for low latency. The input's level is measured for the meter.
@MainActor
public final class RigPlayer {
    /// Why the rig could not start.
    public enum Failure: Error, Equatable {
        /// No input is connected or allowed.
        case noInput
    }

    private let engine: AVAudioEngine
    private let chain = RigChain()
    private let meter = LevelMeter()
    /// The input's format the rig is connected at; nil until its first
    /// start. Connections keep their formats as the devices change, so a
    /// start at another format connects anew.
    private var connectedFormat: AVAudioFormat?
    private var devices: DeviceChangeObserver?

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
    /// sound) instead of through the rig.
    public var passesThrough = false {
        didSet { chain.passThrough(passesThrough, otherwise: rig) }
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

    /// Starts playing the input through the rig.
    public func start() throws {
        guard !isRunning else { return }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else { throw Failure.noInput }
        if format != connectedFormat {
            connect(input, at: format)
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
        try engine.start()
        isRunning = true
    }

    /// Connects `input` through the rig to the output, with its meter, at
    /// `format`: at the first start, and after the devices changed to
    /// another format. A looper attached before captures from here on.
    private func connect(_ input: AVAudioInputNode, at format: AVAudioFormat) {
        chain.connect(from: input, to: engine.mainMixerNode, in: engine, format: format)
        // The meter tapped at the format before, if any: one tap a bus.
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 512, format: format, block: meter.tap())
        connectedFormat = format
        guard looper != nil else { return }
        disconnectCapture()
        connectCapture(wet: looperWet)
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
    private var looperWet = true

    /// The rate the input runs at, as the devices there are now give it:
    /// a looper records the input's samples one for one, so it is made at
    /// this rate, the engine's mixer converting what it plays.
    public var inputSampleRate: Double {
        engine.inputNode.outputFormat(forBus: 0).sampleRate
    }

    /// Plays `looper` in the rig's engine, on the same clock as the guitar,
    /// recording the guitar after the rig (`wet`) or as it comes in.
    /// Throws, and stops, when the rig was playing and can't start again.
    public func attach(_ looper: RigLooper, wet: Bool) throws {
        try detachLooper()
        let wasRunning = isRunning
        engine.stop()
        let source = looper.sourceNode()
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: nil)
        looperSource = source
        self.looper = looper
        connectCapture(wet: wet)
        looper.latencyFrames = latencyFrames()
        try restart(ifRunning: wasRunning)
    }

    /// Records the guitar after the rig (`wet`) or as it comes in.
    /// Throws, and stops, when the rig was playing and can't start again.
    public func captureLooper(wet: Bool) throws {
        guard looper != nil else { return }
        let wasRunning = isRunning
        engine.stop()
        disconnectCapture()
        connectCapture(wet: wet)
        try restart(ifRunning: wasRunning)
    }

    /// Stops the looper and takes it out of the engine, telling it its
    /// clock stopped: put in again, it keeps an overdub it was recording
    /// as the rig played, as a hardware looper's Stop does, and leaves out
    /// one armed, or one the rig's stop cut. Throws, and stops, when the
    /// rig was playing and can't start again.
    public func detachLooper() throws {
        guard let source = looperSource else { return }
        let wasRunning = isRunning
        engine.stop()
        disconnectCapture()
        engine.detach(source)
        if wasRunning { looper?.takenOut() } else { looper?.rigStopped() }
        looperSource = nil
        looper = nil
        try restart(ifRunning: wasRunning)
    }

    /// Starts the engine again after it was rewired, if it was running. One
    /// that can't start (its sound device gone) leaves the rig stopped, so it
    /// never says it plays while nothing is heard.
    private func restart(ifRunning wasRunning: Bool) throws {
        guard wasRunning else { return }
        do {
            try engine.start()
        } catch {
            stop()
            throw error
        }
    }

    private func connectCapture(wet: Bool) {
        looperWet = wet
        // Before the first start the rig's units aren't in the engine yet;
        // start() connects the capture then.
        guard let looper, connectedFormat != nil else { return }
        looper.restartCapture()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, let first = chain.units.first else { return }
        if wet, let last = chain.units.last {
            last.installTap(onBus: 0, bufferSize: 512, format: nil, block: looper.tapBlock())
            looperTapped = true
        } else {
            let sink = looper.sinkNode()
            engine.attach(sink)
            engine.connect(
                input,
                to: [
                    AVAudioConnectionPoint(node: first, bus: 0),
                    AVAudioConnectionPoint(node: sink, bus: 0),
                ], fromBus: 0, format: format)
            looperSink = sink
        }
    }

    private func disconnectCapture() {
        if looperTapped {
            chain.units.last?.removeTap(onBus: 0)
            looperTapped = false
        }
        if let sink = looperSink {
            engine.detach(sink)
            looperSink = nil
            if let first = chain.units.first {
                let format = engine.inputNode.outputFormat(forBus: 0)
                engine.connect(engine.inputNode, to: first, format: format)
            }
        }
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
        guard let unit = engine.outputNode.audioUnit else { return }
        var frames = MetronomePlayer.lowLatencyFrames
        _ = AudioUnitSetProperty(
            unit, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0, &frames,
            UInt32(MemoryLayout<UInt32>.size))
    }
}

/// The input's peak level, written by the tap's thread and read by the main
/// actor.
private final class LevelMeter: Sendable {
    private let level = Atomic<UInt32>(0)

    var peak: Float { Float(bitPattern: level.load(ordering: .relaxed)) }

    func reset() { level.store(0, ordering: .relaxed) }

    /// The tap: each block's peak.
    func tap() -> AVAudioNodeTapBlock {
        { [self] buffer, _ in
            guard let samples = buffer.floatChannelData?[0] else { return }
            var peak: Float = 0
            for frame in 0..<Int(buffer.frameLength) { peak = max(peak, abs(samples[frame])) }
            level.store(min(peak, 1).bitPattern, ordering: .relaxed)
        }
    }
}
