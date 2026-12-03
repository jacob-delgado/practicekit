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
            chain.connect(from: input, to: engine.mainMixerNode, in: engine, format: format)
            input.installTap(onBus: 0, bufferSize: 512, format: format, block: meter.tap())
            isConnected = true
        }
        chain.apply(rig)
        if passesThrough { chain.passThrough(true, otherwise: rig) }
        Self.requestLowLatency(engine)
        try engine.start()
        isRunning = true
    }

    /// Stops the input and the rig.
    public func stop() {
        engine.stop()
        isRunning = false
        meter.reset()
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
