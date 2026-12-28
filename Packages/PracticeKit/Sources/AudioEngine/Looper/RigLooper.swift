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
    package var latencyFrames: Int {
        get { shared.latencyFrames.load(ordering: .relaxed) }
        set { shared.latencyFrames.store(newValue, ordering: .relaxed) }
    }

    /// The node that plays the backing and the loop.
    func sourceNode() -> AVAudioSourceNode {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        return AVAudioSourceNode(
            format: format ?? AVAudioFormat(), renderBlock: shared.renderBlock())
    }

    /// The node that captures the guitar as it comes in, on the input's
    /// `channel` (0 for input 1).
    func sinkNode(of channel: InputChannel) -> AVAudioSinkNode {
        AVAudioSinkNode(receiverBlock: shared.receiverBlock(of: channel))
    }

    /// The tap that captures the guitar after the rig, on `channel`.
    nonisolated func tapBlock(of channel: InputChannel) -> AudioTap {
        shared.tapBlock(of: channel)
    }

    /// The rig's engine stopped, and the looper's clock with it; the rig
    /// says so as it stops it, or takes the looper out. On its first block
    /// after the engine runs again, before it records any more, the looper
    /// leaves out the layer armed or being recorded, which the guitar no
    /// longer reached, and every Record asked by now (none is asked while
    /// the rig is stopped), and plays on from the loop's top.
    package func rigStopped() {
        // Before the releasing count: a block that sees the stop sees these.
        shared.recordsAskedByStop.store(control.record, ordering: .relaxed)
        shared.stopKeepsOverdub.store(false, ordering: .relaxed)
        shared.rigStops.wrappingAdd(1, ordering: .releasing)
    }

    /// Stop Looper took the looper out of the rig as it played; the rig
    /// says so as it takes it out. As ``rigStopped()``, but an overdub
    /// being recorded ends there and is kept, as far as it was played.
    package func takenOut() {
        shared.recordsAskedByStop.store(control.record, ordering: .relaxed)
        shared.stopKeepsOverdub.store(true, ordering: .relaxed)
        shared.rigStops.wrappingAdd(1, ordering: .releasing)
    }

    /// Starts capturing afresh, as the rig's engine starts again or is
    /// rewired: the next block's time sets where it lands, and what the
    /// ring held from before is left unread.
    package func restartCapture() {
        shared.firstHost.store(0, ordering: .releasing)
    }

    /// Renders `frames` through the looper's own render block, on the
    /// caller's thread, and returns them: for tests, which open no device.
    /// Elsewhere a block rendered offline carries no host time; this one is
    /// given `hostTime`, which places the guitar captured. Never called on a
    /// looper a running engine renders, whose render thread owns the track.
    package func renderOffline(frames: Int, atHostTime hostTime: UInt64) -> [Float] {
        var out = [Float](repeating: 0, count: frames)
        var time = Self.timeStamp(hostTime)
        var isSilence = ObjCBool(false)
        let render = shared.renderBlock()
        out.withUnsafeMutableBufferPointer { samples in
            var list = AudioBufferList(
                mNumberBuffers: 1,
                mBuffers: AudioBuffer(
                    mNumberChannels: 1, mDataByteSize: UInt32(frames * 4),
                    mData: samples.baseAddress))
            _ = render(&isSilence, &time, AVAudioFrameCount(frames), &list)
        }
        return out
    }

    /// Hands `samples` to the looper's capture of the guitar as it comes
    /// in, through its own receiver block on the caller's thread, the block
    /// arriving at host time `hostTime`: for tests, which open no input.
    package func receiveOffline(_ samples: [Float], atHostTime hostTime: UInt64) {
        receiveOffline([samples], heardOn: 0, atHostTime: hostTime)
    }

    /// Hands an interface's `inputs`, a buffer each as the engine gives
    /// them, to the looper's capture of the guitar as it comes in on
    /// input `channel` (0 for input 1), as ``receiveOffline(_:atHostTime:)``
    /// does one.
    package func receiveOffline(
        _ inputs: [[Float]], heardOn channel: Int, atHostTime hostTime: UInt64
    ) {
        var time = Self.timeStamp(hostTime)
        let receive = shared.receiverBlock(of: InputChannel(channel))
        let copies = inputs.map { input in
            let copy = UnsafeMutableBufferPointer<Float>.allocate(capacity: input.count)
            _ = copy.initialize(from: input)
            return copy
        }
        let list = AudioBufferList.allocate(maximumBuffers: inputs.count)
        defer {
            copies.forEach { $0.deallocate() }
            free(list.unsafeMutablePointer)
        }
        for (index, copy) in copies.enumerated() {
            list[index] = AudioBuffer(
                mNumberChannels: 1, mDataByteSize: UInt32(copy.count * 4),
                mData: copy.baseAddress)
        }
        let frames = inputs.map(\.count).min() ?? 0
        _ = receive(&time, AVAudioFrameCount(frames), list.unsafePointer)
    }

    /// Hands the rig's `outputs`, a channel each, as its last unit gives
    /// them, to the looper's capture of the guitar after the rig on input
    /// `channel` (0 for input 1), through its own tap on the caller's
    /// thread, the block arriving at host time `hostTime`: for tests,
    /// which open no input.
    package func tapOffline(
        _ outputs: [[Float]], heardOn channel: Int, atHostTime hostTime: UInt64
    ) {
        let frames = outputs.map(\.count).min() ?? 0
        guard
            let format = AVAudioFormat(
                standardFormatWithSampleRate: sampleRate,
                channels: AVAudioChannelCount(outputs.count)),
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
            let channels = buffer.floatChannelData
        else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        for (index, output) in outputs.enumerated() {
            channels[index].update(from: output, count: frames)
        }
        shared.tapBlock(of: InputChannel(channel))(
            AVReadOnlyAudioPCMBuffer(copying: buffer), AVAudioTime(hostTime: hostTime))
    }

    private static func timeStamp(_ hostTime: UInt64) -> AudioTimeStamp {
        var time = AudioTimeStamp()
        time.mHostTime = hostTime
        time.mFlags = .hostTimeValid
        return time
    }
}

/// What the main actor, the input thread and the render thread share.
/// `control`, `groove`, the ring and the atomics are synchronized; the
/// track, the capture position and the stops taken up are touched only by
/// the render thread, or, out of any engine, by the offline seam
/// (`RigLooper.renderOffline`, `receiveOffline`) on its caller's thread,
/// for tests.
final class LooperShared: @unchecked Sendable {
    let control = Mutex(LooperControl())
    let groove = Mutex<[Float]?>(nil)
    let ring = SampleRing(capacity: 96_000)
    let firstHost = Atomic<UInt64>(0)
    /// Where in the ring the block that set `firstHost` begins: what the
    /// input wrote before it, after the render thread last read, is from
    /// before the capture restarted.
    let firstSample = Atomic<Int>(0)
    let latencyFrames = Atomic<Int>(0)
    /// How many times the rig's engine has stopped, counted by the main
    /// actor as the rig stops it, and the Records asked by the latest stop.
    let rigStops = Atomic<Int>(0)
    let recordsAskedByStop = Atomic<Int>(0)
    /// Whether the latest stop was Stop Looper's as the rig played, which
    /// keeps an overdub being recorded; the rig's own stop leaves it out.
    let stopKeepsOverdub = Atomic<Bool>(false)
    let phase = Atomic<Int>(0)
    let layers = Atomic<Int>(0)
    let beat = Atomic<Int>(0)
    private let track: LoopTrack
    private var lastControl = LooperControl()
    private var captureStart: Int?
    private var captured = 0
    private var capturedFromHost: UInt64 = 0
    private var rigStopsTaken = 0

    init(track: LoopTrack) {
        self.track = track
    }

    var sampleRate: Double { track.sampleRate }

    nonisolated func renderBlock() -> AVAudioSourceNodeRenderBlock {
        { [self] _, timestamp, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard let data = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else {
                return kAudioUnitErr_InvalidParameter
            }
            if let latest = control.withLockIfAvailable({ $0 }) { lastControl = latest }
            // First, so nothing captured or rendered lands in a layer the
            // rig's stop cut.
            let stops = rigStops.load(ordering: .acquiring)
            if stops != rigStopsTaken {
                // Stop Looper keeps an overdub only as the one stop not
                // taken up: a rig's stop before it cut the take already.
                let keepsOverdub =
                    stopKeepsOverdub.load(ordering: .relaxed) && stops == rigStopsTaken &+ 1
                let asked = recordsAskedByStop.load(ordering: .relaxed)
                rigStopsTaken = stops
                if keepsOverdub {
                    track.takenOut(recordsAsked: asked)
                } else {
                    track.rigStopped(recordsAsked: asked)
                }
            }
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
            ring.skip(to: firstSample.load(ordering: .relaxed))
        }
        guard let start = captureStart else { return }
        ring.read { samples in
            track.capture(samples, at: start + captured)
            captured += samples.count
        }
    }

    /// Notes the first block's time and where it begins in the ring, then
    /// queues the samples, `stride` apart.
    private func receive(_ samples: UnsafePointer<Float>, count: Int, stride: Int, host: UInt64) {
        if firstHost.load(ordering: .relaxed) == 0, host != 0 {
            firstSample.store(ring.writtenCount, ordering: .relaxed)
            firstHost.store(host, ordering: .releasing)
        }
        ring.write(from: samples, count: count, stride: stride)
    }

    nonisolated func receiverBlock(of channel: InputChannel) -> AVAudioSinkNodeReceiverBlock {
        { [self] timestamp, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(
                UnsafeMutablePointer(mutating: bufferList))
            guard let heard = buffers.floats(ofChannel: channel) else { return noErr }
            receive(
                heard.samples, count: Int(frameCount), stride: heard.stride,
                host: timestamp.pointee.mHostTime)
            return noErr
        }
    }

    func tapBlock(of channel: InputChannel) -> AudioTap {
        { [self] buffer, time in
            buffer.withChannel(channel) { samples, stride, frames in
                samples.withUnsafeBufferPointer { pointer in
                    guard let data = pointer.baseAddress else { return }
                    receive(data, count: frames, stride: stride, host: time.hostTime)
                }
            }
        }
    }
}
