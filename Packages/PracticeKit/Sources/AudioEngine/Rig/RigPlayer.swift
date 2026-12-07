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

    private let engine = AVAudioEngine()
    private let chain = RigChain()
    private let meter = LevelMeter()
    private var isConnected = false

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
    public init() {}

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
        if !isConnected {
            try chain.connect(from: input, to: engine.mainMixerNode, in: engine, format: format)
            try input.installAudioTap(
                onBus: 0, bufferSize: 512, format: format, tapProvider: meter.tap())
            isConnected = true
            // A looper attached before the first start captures from here on.
            if looper != nil {
                try disconnectCapture()
                try connectCapture(wet: looperWet)
            }
        }
        chain.apply(rig)
        if passesThrough { chain.passThrough(true, otherwise: rig) }
        Self.requestLowLatency(engine)
        try engine.start()
        isRunning = true
    }

    /// The looper playing in this engine, if one is attached.
    public private(set) var looper: RigLooper?
    private var looperSource: AVAudioSourceNode?
    private var looperSink: AVAudioSinkNode?
    private var looperTapped = false
    private var looperWet = true

    /// The rate the rig plays at: a looper for it is made at this rate.
    public var outputSampleRate: Double {
        engine.mainMixerNode.outputFormat(forBus: 0).sampleRate
    }

    /// Plays `looper` in the rig's engine, on the same clock as the guitar,
    /// recording the guitar after the rig (`wet`) or as it comes in. Throws,
    /// leaving the rig stopped, when the engine refuses the looper or the
    /// rig was playing and can't start again.
    public func attach(_ looper: RigLooper, wet: Bool) throws {
        try detachLooper()
        try rewire {
            let source = looper.sourceNode()
            engine.attach(source)
            looperSource = source
            self.looper = looper
            try engine.connectNode(source, to: engine.mainMixerNode, format: nil)
            try connectCapture(wet: wet)
            let input = engine.inputNode
            let rate = max(input.outputFormat(forBus: 0).sampleRate, 1)
            looper.latencyFrames = Int(
                ((input.presentationLatency + engine.outputNode.presentationLatency) * rate)
                    .rounded())
        }
    }

    /// Records the guitar after the rig (`wet`) or as it comes in. Throws,
    /// leaving the rig stopped, when the engine refuses the change or the
    /// rig was playing and can't start again.
    public func captureLooper(wet: Bool) throws {
        guard looper != nil else { return }
        try rewire {
            try disconnectCapture()
            try connectCapture(wet: wet)
        }
    }

    /// Stops the looper and takes it out of the engine. Throws, leaving the
    /// rig stopped, when the engine refuses the guitar back or the rig was
    /// playing and can't start again.
    public func detachLooper() throws {
        guard let source = looperSource else { return }
        try rewire {
            try disconnectCapture()
            engine.detach(source)
            looperSource = nil
            looper = nil
        }
    }

    /// Makes `change` to the engine's connections, which it must be stopped
    /// for, then starts it again if the rig was playing. A change or a start
    /// that fails leaves the rig stopped, and says why.
    private func rewire(_ change: () throws -> Void) throws {
        let wasRunning = isRunning
        engine.stop()
        do {
            try change()
            if wasRunning { try engine.start() }
        } catch {
            stop()
            throw error
        }
    }

    private func connectCapture(wet: Bool) throws {
        looperWet = wet
        // Before the first start the rig's units aren't in the engine yet;
        // start() connects the capture then.
        guard let looper, isConnected else { return }
        looper.restartCapture()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, let first = chain.units.first else { return }
        if wet, let last = chain.units.last {
            try last.installAudioTap(
                onBus: 0, bufferSize: 512, format: nil, tapProvider: looper.tapBlock())
            looperTapped = true
        } else {
            let sink = looper.sinkNode()
            engine.attach(sink)
            looperSink = sink
            try engine.connectNode(
                input,
                to: [
                    AVAudioConnectionPoint(node: first, bus: 0),
                    AVAudioConnectionPoint(node: sink, bus: 0),
                ], fromBus: 0, format: format)
        }
    }

    private func disconnectCapture() throws {
        if looperTapped {
            chain.units.last?.removeTap(onBus: 0)
            looperTapped = false
        }
        if let sink = looperSink {
            engine.detach(sink)
            looperSink = nil
            if let first = chain.units.first {
                let format = engine.inputNode.outputFormat(forBus: 0)
                try engine.connectNode(engine.inputNode, to: first, format: format)
            }
        }
    }

    /// Stops the input and the rig.
    public func stop() {
        engine.stop()
        isRunning = false
        meter.reset()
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

    /// The tap: each block's peak.
    func tap() -> @Sendable (AVReadOnlyAudioPCMBuffer, AVAudioTime) -> Void {
        { [self] buffer, _ in
            guard case .float(let samples) = buffer.channelData(0) else { return }
            var peak: Float = 0
            for frame in 0..<min(buffer.frameLength, samples.count) {
                peak = max(peak, abs(samples[frame]))
            }
            level.store(min(peak, 1).bitPattern, ordering: .relaxed)
        }
    }
}
