@preconcurrency import AVFoundation
import Synchronization

/// Records the person playing along: one input channel (input 1 of an
/// audio interface, say) captured on the input thread into a ring, drained
/// on the main actor, and placed against the song when it stops.
@MainActor
package final class TakeRecorder {
    /// Why recording could not start.
    enum Failure: Error {
        case noInput
    }

    private let engine: AVAudioEngine
    private var sink: AVAudioSinkNode?
    private var capture: Capture?
    /// The capture the input thread writes into. One it took is kept
    /// until it has taken a later one, however many starts come between
    /// its callbacks: it may still hold it, and must never be the one to
    /// free it.
    private let slot = Handoff<Capture>()
    private var samples: [Float] = []
    private var startAnchor: TakeAnchor?
    /// Where the count-in the take began in brings the song in, and where
    /// the take is kept from. The take is placed from its first sample,
    /// the count-in's first click, but what it heard before it is kept
    /// from (``CountedIn/keptFrom``) is left out.
    private var countedIn = CountedIn.none

    /// A recorder of `engine`'s input; nothing is connected until the
    /// first ``start(channel:countedIn:)``.
    package init(engine: AVAudioEngine) {
        self.engine = engine
    }

    var isRecording: Bool { capture?.isOn.load(ordering: .relaxed) == true }

    /// Starts capturing input `channel` (0 for input 1), for a take begun
    /// in the count-in `countedIn` says, ``CountedIn/none`` for none. The
    /// first time, the input is connected, which restarts the engine once.
    func start(channel: Int, countedIn: CountedIn) throws(Failure) {
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else { throw .noInput }
        if sink == nil { try connect(input, at: format) }
        begin(
            channel: min(max(channel, 0), Int(format.channelCount) - 1),
            sampleRate: format.sampleRate, countedIn: countedIn)
    }

    /// Starts a take of one channel heard at `sampleRate` with nothing
    /// connected: for tests, which open no input, and hand it blocks
    /// through ``inputReceiver()``.
    package func startOffline(sampleRate: Double) {
        begin(channel: 0, sampleRate: sampleRate, countedIn: .none)
    }

    /// What the input's sink is given, which the input thread calls with
    /// each block: for tests, which call it on a thread of their own, as
    /// the input does.
    package nonisolated func inputReceiver() -> AVAudioSinkNodeReceiverBlock {
        Self.receiver(slot)
    }

    /// The sink's receiver, made outside the main actor: the input thread
    /// calls it, and a closure written in a main-actor method, as the
    /// sink's argument, checks on every block that it runs on the main
    /// actor, which aborts the app there.
    private nonisolated static func receiver(
        _ slot: Handoff<Capture>
    ) -> AVAudioSinkNodeReceiverBlock {
        { time, frames, list in
            slot.take()?.take(time, frames, list)
            return noErr
        }
    }

    /// Hands the input thread a fresh capture of `channel`, for a take
    /// begun as `countedIn` says.
    private func begin(channel: Int, sampleRate: Double, countedIn: CountedIn) {
        let capture = Capture(
            ring: SampleRing(capacity: Int(sampleRate * 10)), channel: channel,
            sampleRate: sampleRate)
        samples = []
        startAnchor = nil
        self.countedIn = countedIn
        self.capture = capture
        slot.hand(capture)
        capture.isOn.store(true, ordering: .relaxed)
    }

    /// Connects `input` to a sink that hands each block to the capture
    /// recording then, stopping the song's engine for it. One the engine
    /// refuses is taken out again, and the engine started either way, so
    /// the song plays on as before; it throws then, as when the engine
    /// can't start again, its device gone.
    private func connect(_ input: AVAudioInputNode, at format: AVAudioFormat) throws(Failure) {
        let sink = AVAudioSinkNode(receiverBlock: Self.receiver(slot))
        engine.stop()
        engine.attach(sink)
        let connected = Result {
            try engine.connectNode(input, to: sink, fromBus: 0, toBus: 0, format: format)
        }
        if case .failure = connected { engine.detach(sink) }
        do { try engine.start() } catch { throw .noInput }
        guard case .success = connected else { throw .noInput }
        self.sink = sink
    }

    /// Moves what was captured to the main actor; the first anchor after the
    /// first sample places the take.
    package func drain(anchor: TakeAnchor?) {
        guard let capture else { return }
        capture.ring.read { samples += $0 }
        if startAnchor == nil, capture.firstHostSeconds != nil { startAnchor = anchor }
    }

    /// Stops and returns what was recorded, placed against the song; nil
    /// when nothing was heard, the song was not playing, or it was stopped
    /// before the song came in (in a count-in).
    package func stop(
        anchor: TakeAnchor?, inputLatency: Double, outputLatency: Double, songRate: Double
    ) -> Recording? {
        guard let capture else { return nil }
        capture.isOn.store(false, ordering: .relaxed)
        drain(anchor: anchor)
        self.capture = nil
        guard let placing = startAnchor, let first = capture.firstHostSeconds else { return nil }
        let start = TakeAnchor.sourceStart(
            capturedAt: first, inputLatency: inputLatency, outputLatency: outputLatency,
            anchor: placing)
        return Recording(
            samples: samples, sampleRate: capture.sampleRate, songRate: songRate,
            sourceStart: start, speed: placing.speed, countedIn: countedIn)
    }
}

/// One recording's capture, shared by the input thread (which writes) and
/// the main actor (which reads). The ring and the atomics are the only
/// state either side touches, which is why @unchecked Sendable is sound.
private final class Capture: @unchecked Sendable {
    let ring: SampleRing
    let channel: Int
    let sampleRate: Double
    let isOn = Atomic<Bool>(false)
    private let firstHost = Atomic<UInt64>(0)

    init(ring: SampleRing, channel: Int, sampleRate: Double) {
        self.ring = ring
        self.channel = channel
        self.sampleRate = sampleRate
    }

    /// When the first sample reached the app, in host seconds.
    var firstHostSeconds: Double? {
        let ticks = firstHost.load(ordering: .acquiring)
        return ticks == 0 ? nil : AVAudioTime.seconds(forHostTime: ticks)
    }

    /// Takes one input block on the input thread: no locks, no allocation.
    func take(
        _ time: UnsafePointer<AudioTimeStamp>, _ frames: AVAudioFrameCount,
        _ list: UnsafePointer<AudioBufferList>
    ) {
        guard isOn.load(ordering: .relaxed) else { return }
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        let interleaved = buffers.count == 1 && buffers[0].mNumberChannels > 1
        let buffer = buffers[interleaved ? 0 : min(channel, buffers.count - 1)]
        guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { return }
        if firstHost.load(ordering: .relaxed) == 0, time.pointee.mFlags.contains(.hostTimeValid) {
            firstHost.store(time.pointee.mHostTime, ordering: .releasing)
        }
        let stride = interleaved ? Int(buffer.mNumberChannels) : 1
        ring.write(
            from: data + (interleaved ? min(channel, stride - 1) : 0), count: Int(frames),
            stride: stride)
    }
}
