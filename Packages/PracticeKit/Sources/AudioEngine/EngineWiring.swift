@preconcurrency import AVFoundation
import PracticeVocabulary

/// A tap's closure, handed each block the tapped bus delivers, read only,
/// and the time it was heard: off the real-time threads, and outside any
/// actor, being `@Sendable`.
typealias AudioTap = @Sendable (AVReadOnlyAudioPCMBuffer, AVAudioTime) -> Void

extension AVAudioEngine {
    /// Connects `node` to the main mixer at `format`, unless it plays into
    /// a node already: a player connected as its engine first starts, or
    /// one put in as the engine refused a change. Throws when the engine
    /// refuses.
    func connectToMainMixerIfUnconnected(_ node: AVAudioNode, format: AVAudioFormat?) throws {
        guard outputConnectionPoints(for: node, outputBus: 0).isEmpty else { return }
        try connectNode(node, to: mainMixerNode, format: format)
    }
}

/// The guitar's samples in one block, read as an ``InputChannel`` says:
/// one input's, or a stereo pair's two folded to one, their average, as a
/// mono amp hears them; their level is the louder side's (``peak()``). It
/// points into the block and copies nothing, so a
/// render or input thread may read through it, while the block lasts.
struct HeardInput {
    private let first: UnsafePointer<Float>
    private let second: UnsafePointer<Float>?
    /// How far apart one frame's sample is from the next.
    private let stride: Int
    /// How many frames there are.
    let frames: Int

    /// The guitar heard in `frames` frames: `first`'s samples, and
    /// `second`'s, if any, `stride` apart.
    init(first: UnsafePointer<Float>, second: UnsafePointer<Float>?, stride: Int, frames: Int) {
        self.first = first
        self.second = second
        self.stride = stride
        self.frames = frames
    }

    /// The guitar's sample at `frame`.
    subscript(frame: Int) -> Float {
        let index = frame * stride
        guard let second else { return first[index] }
        return (first[index] + second[index]) / 2
    }

    /// The loudest sample of either side, not of the fold: a pair's side
    /// near full scale clips the interface however quiet the other is,
    /// which the fold would halve.
    func peak() -> Float {
        var peak: Float = 0
        for frame in 0..<frames {
            let index = frame * stride
            peak = max(peak, abs(first[index]))
            if let second { peak = max(peak, abs(second[index])) }
        }
        return peak
    }
}

extension AVReadOnlyAudioPCMBuffer {
    /// Hands `body` the guitar's samples as `channel` reads them
    /// (``HeardInput``). Interleaved, each input's span holds every
    /// channel from the input's first sample, so the samples are a
    /// channel count apart; deinterleaved, they are next to each other.
    /// Nil for samples that aren't floats, or none.
    func withHeard<Result>(_ channel: InputChannel, _ body: (HeardInput) -> Result) -> Result? {
        let inputs = channel.inputs(among: Int(format.channelCount))
        let stride = max(self.stride, 1)
        guard case .float(let firstSpan) = channelData(inputs.first) else { return nil }
        return firstSpan.withUnsafeBufferPointer { first -> Result? in
            guard let firstStart = first.baseAddress else { return nil }
            let frames = min(frameLength, (first.count + stride - 1) / stride)
            guard let secondInput = inputs.second else {
                return body(
                    HeardInput(first: firstStart, second: nil, stride: stride, frames: frames))
            }
            guard case .float(let secondSpan) = channelData(secondInput) else { return nil }
            return secondSpan.withUnsafeBufferPointer { second -> Result? in
                guard let secondStart = second.baseAddress else { return nil }
                return body(
                    HeardInput(
                        first: firstStart, second: secondStart, stride: stride,
                        frames: min(frames, (second.count + stride - 1) / stride)))
            }
        }
    }
}

extension UnsafeMutableAudioBufferListPointer {
    /// The guitar's `frames` samples in the list, as `channel` reads them
    /// (``HeardInput``): a buffer each input, deinterleaved, or their
    /// places in the one buffer, interleaved. Nil with no samples. Reads
    /// no more than the list, so a render or input thread may call it.
    func heard(_ channel: InputChannel, frames: Int) -> HeardInput? {
        guard !isEmpty else { return nil }
        guard count == 1 else {
            let inputs = channel.inputs(among: count)
            let buffer = self[inputs.first]
            guard let first = buffer.mData?.assumingMemoryBound(to: Float.self) else { return nil }
            let second = inputs.second.flatMap {
                self[$0].mData?.assumingMemoryBound(to: Float.self)
            }
            return HeardInput(
                first: first, second: second.map { UnsafePointer($0) },
                stride: Int(Swift.max(buffer.mNumberChannels, 1)), frames: frames)
        }
        guard let data = self[0].mData?.assumingMemoryBound(to: Float.self) else { return nil }
        let channels = Int(Swift.max(self[0].mNumberChannels, 1))
        let inputs = channel.inputs(among: channels)
        return HeardInput(
            first: data + inputs.first, second: inputs.second.map { UnsafePointer(data + $0) },
            stride: channels, frames: frames)
    }
}
