import Audio
import CSignalsmith

/// Slows down, speeds up and transposes audio without the one changing the
/// other, using Signalsmith Stretch (chosen in `spikes/stretch-compare`).
///
/// Not thread-safe: a stretcher belongs to one thread. The player keeps one on
/// the audio render thread and calls the pointer-based ``process(input:inputFrames:output:outputFrames:)``,
/// which never allocates.
public final class TimeStretcher {
    private let handle: OpaquePointer
    /// Channels per frame.
    public let channels: Int

    /// A stretcher for `channels` channels at `sampleRate`.
    public init(channels: Int, sampleRate: Double) {
        self.channels = channels
        handle = pk_stretcher_create(Int32(channels), Float(sampleRate))
    }

    deinit {
        pk_stretcher_destroy(handle)
    }

    /// The pitch shift applied to everything processed from now on.
    public var transpose = Semitones(0) {
        didSet { pk_stretcher_set_transpose(handle, Float(transpose.value)) }
    }

    /// Frames of input to supply ahead of the playback position.
    public var inputLatency: Int { Int(pk_stretcher_input_latency(handle)) }
    /// Frames the output trails the playback position by.
    public var outputLatency: Int { Int(pk_stretcher_output_latency(handle)) }

    /// Clears internal state, for a jump to another position.
    public func reset() {
        pk_stretcher_reset(handle)
    }

    /// Primes the stretcher with input after a reset, so output starts
    /// without a fade-in. Supply at least ``inputLatency`` frames.
    public func seek(input: UnsafePointer<UnsafePointer<Float>?>, frames: Int, playbackRate: Double)
    {
        pk_stretcher_seek(handle, input, Int32(frames), playbackRate)
    }

    /// Jumps to a new position: clears the internal state, then takes
    /// `frames` of input from there on (``outputSeekLength(speed:)``), so
    /// the next output starts with it at full level and no latency.
    public func outputSeek(input: UnsafePointer<UnsafePointer<Float>?>, frames: Int) {
        pk_stretcher_output_seek(handle, input, Int32(frames))
    }

    /// The input ``outputSeek(input:frames:)`` takes at `speed`.
    public func outputSeekLength(speed: Double) -> Int {
        Int(pk_stretcher_output_seek_length(handle, speed))
    }

    /// Array convenience over the pointer API (allocates; not for the render
    /// thread).
    public func outputSeek(_ input: [[Float]]) {
        let frames = input.first?.count ?? 0
        let source = Planar(input, frames: frames)
        withExtendedLifetime(source) { outputSeek(input: source.readable, frames: frames) }
    }

    /// Consumes `inputFrames` and writes exactly `outputFrames` per channel;
    /// the ratio is the speed. Allocation-free, for the render thread.
    public func process(
        input: UnsafePointer<UnsafePointer<Float>?>, inputFrames: Int,
        output: UnsafePointer<UnsafeMutablePointer<Float>?>, outputFrames: Int
    ) {
        pk_stretcher_process(handle, input, Int32(inputFrames), output, Int32(outputFrames))
    }

    /// Array convenience over the pointer API (allocates; not for the render
    /// thread).
    public func process(_ input: [[Float]], outputFrames: Int) -> [[Float]] {
        let frames = input.first?.count ?? 0
        let source = Planar(input, frames: frames)
        let target = Planar(channels: channels, frames: outputFrames)
        withExtendedLifetime(source) {
            process(
                input: source.readable, inputFrames: frames, output: target.writable,
                outputFrames: outputFrames)
        }
        return target.arrays()
    }

    /// Renders a whole buffer at `speed` (below 1 is slower) and `transpose`,
    /// exactly `frameCount / speed` frames long and aligned with the input: the
    /// stretcher is primed with the opening frames and flushed at the end, and
    /// its latency is trimmed. For exported practice files.
    public static func render(
        _ buffer: AudioSamples, speed: Double, transpose: Semitones
    )
        -> AudioSamples
    {
        let stretcher = TimeStretcher(
            channels: buffer.channels.count, sampleRate: buffer.sampleRate)
        stretcher.transpose = transpose
        let inputLength = buffer.frameCount
        let outputLength = Int((Double(inputLength) / speed).rounded())
        let (inLatency, outLatency) = (stretcher.inputLatency, stretcher.outputLatency)
        let primeLength = min(inLatency, inputLength)

        let prime = Planar(buffer.channels, frames: primeLength)
        let rest = Planar(
            buffer.channels, offset: primeLength, frames: inputLength - primeLength + inLatency)
        let output = Planar(channels: buffer.channels.count, frames: outputLength + outLatency)
        let tail = output.pointers.map { UnsafeMutablePointer<Float>?($0 + outputLength) }

        // The pointers are only borrowed: keep their storage alive past its
        // last use in Swift's eyes, while the C side reads it.
        withExtendedLifetime((prime, rest)) {
            stretcher.seek(input: prime.readable, frames: primeLength, playbackRate: speed)
            stretcher.process(
                input: rest.readable, inputFrames: rest.frames, output: output.writable,
                outputFrames: outputLength)
        }
        pk_stretcher_flush(stretcher.handle, tail, Int32(outLatency))
        return AudioSamples(
            channels: output.arrays(from: outLatency), sampleRate: buffer.sampleRate)
    }
}
