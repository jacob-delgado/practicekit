@preconcurrency import AVFoundation
import Synchronization

/// The looper inside the rig's engine, so the backing, the guitar and the
/// loop share one clock and stay sample-locked. Records the guitar as heard
/// through the rig (wet) or as it comes in (dry).
@MainActor
public final class RigLooper {
    private let shared: LooperShared
    /// Groove bars handed to the audio thread, kept so it never frees one.
    private var keptGrooves: [[Float]] = []

    /// A looper at `sampleRate`; nothing sounds until a rig player attaches it.
    public init(sampleRate: Double) {
        shared = LooperShared(track: LoopTrack(sampleRate: sampleRate))
    }

    /// Frames a second.
    public var sampleRate: Double { shared.sampleRate }

    /// What it is asked: tempo, bars, levels and the record, undo and
    /// clear counters.
    public var control = LooperControl() {
        didSet { shared.control.withLock { $0 = control } }
    }

    /// Plays `bar` (one bar of groove at the control's tempo), or a click
    /// when empty.
    public func use(groove bar: [Float]) {
        keptGrooves.append(bar)
        shared.groove.withLock { $0 = bar }
    }

    /// Empty, waiting for the bar, recording or looping.
    public var phase: LoopTrack.Phase {
        LoopTrack.Phase(rawValue: shared.phase.load(ordering: .relaxed)) ?? .empty
    }

    /// Layers recorded.
    public var layerCount: Int { shared.layers.load(ordering: .relaxed) }

    /// The beat now playing, 0 to 3.
    public var beat: Int { shared.beat.load(ordering: .relaxed) }

    /// Frames between the guitar being played and reaching the looper.
    var latencyFrames: Int {
        get { shared.latencyFrames.load(ordering: .relaxed) }
        set { shared.latencyFrames.store(newValue, ordering: .relaxed) }
    }

    /// The node that plays the backing and the loop.
    func sourceNode() -> AVAudioSourceNode {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        return AVAudioSourceNode(
            format: format ?? AVAudioFormat(), renderBlock: shared.renderBlock())
    }

    /// The node that captures the guitar as it comes in.
    func sinkNode() -> AVAudioSinkNode {
        AVAudioSinkNode(receiverBlock: shared.receiverBlock())
    }

    /// The tap that captures the guitar after the rig.
    nonisolated func tapBlock() -> @Sendable (AVReadOnlyAudioPCMBuffer, AVAudioTime) -> Void {
        shared.tapBlock()
    }

    /// Starts capturing afresh: the next block's time sets where it lands.
    func restartCapture() {
        shared.firstHost.store(0, ordering: .releasing)
    }
}

/// What the main actor, the input thread and the render thread share.
/// `control`, `groove`, the ring and the atomics are synchronized; the
/// track and the capture position are touched only by the render thread.
final class LooperShared: @unchecked Sendable {
    let control = Mutex(LooperControl())
    let groove = Mutex<[Float]?>(nil)
    let ring = SampleRing(capacity: 96_000)
    let firstHost = Atomic<UInt64>(0)
    let latencyFrames = Atomic<Int>(0)
    let phase = Atomic<Int>(0)
    let layers = Atomic<Int>(0)
    let beat = Atomic<Int>(0)
    private let track: LoopTrack
    private var lastControl = LooperControl()
    private var captureStart: Int?
    private var captured = 0
    private var capturedFromHost: UInt64 = 0

    init(track: LoopTrack) {
        self.track = track
    }

    var sampleRate: Double { track.sampleRate }

    func renderBlock() -> AVAudioSourceNodeRenderBlock {
        { [self] _, timestamp, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard let data = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else {
                return kAudioUnitErr_InvalidParameter
            }
            if let latest = control.withLockIfAvailable({ $0 }) { lastControl = latest }
            _ = groove.withLockIfAvailable { bar in
                if let bar { track.use(groove: bar) }
                bar = nil
            }
            drainCapture(at: timestamp.pointee)
            let out = UnsafeMutableBufferPointer(start: data, count: Int(frameCount))
            track.render(lastControl, into: out)
            for index in 1..<max(buffers.count, 1) {
                buffers[index].mData?.copyMemory(from: data, byteCount: Int(frameCount) * 4)
            }
            phase.store(track.phase.rawValue, ordering: .relaxed)
            layers.store(track.layerCount, ordering: .relaxed)
            let bar = LoopTrack.framesPerBar(bpm: lastControl.bpm, sampleRate: track.sampleRate)
            beat.store(bar > 0 ? (track.frame % bar) * 4 / bar : 0, ordering: .relaxed)
            return noErr
        }
    }

    /// Moves captured guitar into the track, placed by when it was played:
    /// the first sample's host time, back by the round-trip latency.
    private func drainCapture(at time: AudioTimeStamp) {
        let first = firstHost.load(ordering: .acquiring)
        guard first != 0, time.mFlags.contains(.hostTimeValid) else { return }
        if captureStart == nil || capturedFromHost != first {
            let seconds =
                AVAudioTime.seconds(forHostTime: first)
                - AVAudioTime.seconds(forHostTime: time.mHostTime)
            captureStart =
                track.frame + Int((seconds * track.sampleRate).rounded())
                - latencyFrames.load(ordering: .relaxed)
            captured = 0
            capturedFromHost = first
        }
        guard let start = captureStart else { return }
        ring.read { samples in
            track.capture(samples, at: start + captured)
            captured += samples.count
        }
    }

    /// Notes the first block's time, then queues the first channel.
    private func receive(_ samples: UnsafePointer<Float>, count: Int, stride: Int, host: UInt64) {
        if firstHost.load(ordering: .relaxed) == 0, host != 0 {
            firstHost.store(host, ordering: .releasing)
        }
        ring.write(from: samples, count: count, stride: stride)
    }

    func receiverBlock() -> AVAudioSinkNodeReceiverBlock {
        { [self] timestamp, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(
                UnsafeMutablePointer(mutating: bufferList))
            guard let first = buffers.first,
                let data = first.mData?.assumingMemoryBound(to: Float.self)
            else { return noErr }
            let channels = Int(max(first.mNumberChannels, 1))
            receive(
                data, count: Int(frameCount), stride: channels, host: timestamp.pointee.mHostTime)
            return noErr
        }
    }

    func tapBlock() -> @Sendable (AVReadOnlyAudioPCMBuffer, AVAudioTime) -> Void {
        { [self] buffer, time in
            guard case .float(let samples) = buffer.channelData(0) else { return }
            // Interleaved, the first channel's span holds every channel.
            let stride = max(buffer.stride, 1)
            let count = min(buffer.frameLength, samples.count / stride)
            samples.withUnsafeBufferPointer { pointer in
                guard let data = pointer.baseAddress else { return }
                receive(data, count: count, stride: stride, host: time.hostTime)
            }
        }
    }
}
