@preconcurrency import AVFoundation
import Synchronization

/// Records the person playing along: one input channel (input 1 of an
/// audio interface, say) captured on the input thread into a ring, drained
/// on the main actor, and placed against the song when it stops.
@MainActor
final class TakeRecorder {
    /// Why recording could not start.
    enum Failure: Error {
        case noInput
    }

    private let engine: AVAudioEngine
    private var sink: AVAudioSinkNode?
    private var capture: Capture?
    /// The capture the input thread writes into. A capture replaced is
    /// kept a start longer: the input thread may still hold it for one
    /// callback, and must never be the one to free it.
    private let slot = Handoff<Capture>()
    private var samples: [Float] = []
    private var startAnchor: TakeAnchor?
    /// The song frame the take answers the song from: where the count-in
    /// it began in brings the song in, else 0. The take is placed from
    /// its first sample, the count-in's, but answers the song only from
    /// there.
    private var countedInTo = 0

    init(engine: AVAudioEngine) {
        self.engine = engine
    }

    var isRecording: Bool { capture?.isOn.load(ordering: .relaxed) == true }

    /// Starts capturing input `channel` (0 for input 1), for a take that
    /// answers the song from frame `countedInTo`, where the count-in it
    /// begins in brings the song in, 0 for none. The first time, the input
    /// is connected, which restarts the engine once.
    func start(channel: Int, countedInTo: Int) throws(Failure) {
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else { throw .noInput }
        let capture = Capture(
            ring: SampleRing(capacity: Int(format.sampleRate * 10)),
            channel: min(max(channel, 0), Int(format.channelCount) - 1),
            sampleRate: format.sampleRate)
        if sink == nil {
            let sink = AVAudioSinkNode { [slot] time, frames, list in
                slot.take()?.take(time, frames, list)
                return noErr
            }
            engine.stop()
            engine.attach(sink)
            engine.connect(input, to: sink, fromBus: 0, toBus: 0, format: format)
            do { try engine.start() } catch { throw .noInput }
            self.sink = sink
        }
        samples = []
        startAnchor = nil
        self.countedInTo = countedInTo
        self.capture = capture
        slot.hand(capture)
        capture.isOn.store(true, ordering: .relaxed)
    }

    /// Moves what was captured to the main actor; the first anchor after the
    /// first sample places the take.
    func drain(anchor: TakeAnchor?) {
        guard let capture else { return }
        capture.ring.read { samples += $0 }
        if startAnchor == nil, capture.firstHostSeconds != nil { startAnchor = anchor }
    }

    /// Stops and returns what was recorded, placed against the song; nil
    /// when nothing was heard, the song was not playing, or it was stopped
    /// before the song came in (in a count-in).
    func stop(
        anchor: TakeAnchor?, inputLatency: Double, outputLatency: Double, songRate: Double
    ) -> Recording? {
        guard let capture else { return nil }
        capture.isOn.store(false, ordering: .relaxed)
        drain(anchor: anchor)
        self.capture = nil
        guard let placing = startAnchor, let first = capture.firstHostSeconds, !samples.isEmpty
        else { return nil }
        let start = TakeAnchor.sourceStart(
            capturedAt: first, inputLatency: inputLatency, outputLatency: outputLatency,
            anchor: placing)
        let songFrames = Double(samples.count) * songRate / capture.sampleRate * placing.speed
        guard Double(start) + songFrames > Double(countedInTo) else { return nil }
        return Recording(
            samples: samples, sampleRate: capture.sampleRate, songRate: songRate,
            sourceStart: start, speed: placing.speed, countedInTo: countedInTo)
    }
}

/// A recording as the input heard it, placed against the song, before its
/// sound is brought to the song's rate.
public struct Recording: Sendable {
    let samples: [Float]
    let sampleRate: Double
    let songRate: Double
    let sourceStart: Int
    let speed: Double
    /// The song frame the take ends at, where it was recorded past.
    var end: Int?
    /// The song frame a take begun in a count-in was counted in to, 0
    /// where none was: what it heard before, in the count-in, answers none
    /// of the song.
    var countedInTo = 0

    /// The song frame the take answers the song from.
    var songStart: Int { max(sourceStart, countedInTo) }

    /// The take, its sound at the song's rate: work for off the main actor,
    /// as a long take takes a while to convert.
    public func take() -> Take {
        let take = Take(
            samples: Take.resampled(samples, from: sampleRate, to: songRate),
            sourceStart: sourceStart, speed: speed
        ).starting(at: countedInTo)
        return end.map(take.ending(at:)) ?? take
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
