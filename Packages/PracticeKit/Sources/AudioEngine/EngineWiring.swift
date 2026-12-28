@preconcurrency import AVFoundation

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

/// An input of an audio interface as Settings chose it, 0 for input 1,
/// read from the inputs a block holds: the one chosen, or the last there
/// is for one past them, as a microphone has one.
struct InputChannel: Equatable, Sendable {
    /// The input chosen.
    let chosen: Int

    /// Input `chosen`, 0 for input 1.
    init(_ chosen: Int) {
        self.chosen = chosen
    }

    /// The input read among `count` there are: the one chosen, the last
    /// for one past them, the first for a negative one or none.
    func index(among count: Int) -> Int {
        min(max(chosen, 0), max(count - 1, 0))
    }
}

extension AVReadOnlyAudioPCMBuffer {
    /// Reads `channel`'s samples (``InputChannel``): `body` is handed
    /// them, how far apart one frame's sample is from the next, and how
    /// many frames there are. Interleaved, the channel's span holds every
    /// channel from the channel's first sample, so the samples are a
    /// channel count apart; deinterleaved, they are next to each other.
    /// Nil for samples that aren't floats.
    func withChannel<Result>(
        _ channel: InputChannel,
        _ body: (_ samples: Span<Float>, _ stride: Int, _ frames: Int) -> Result
    ) -> Result? {
        let index = channel.index(among: Int(format.channelCount))
        guard case .float(let samples) = channelData(index) else { return nil }
        let stride = max(self.stride, 1)
        return body(samples, stride, min(frameLength, (samples.count + stride - 1) / stride))
    }
}

extension UnsafeMutableAudioBufferListPointer {
    /// `channel`'s samples in the list (``InputChannel``), and how far
    /// apart one frame's sample is from the next: a buffer of its own,
    /// deinterleaved, or its place in the one buffer, interleaved. Nil
    /// with no samples. Reads no more than the list, so a render or input
    /// thread may call it.
    func floats(ofChannel channel: InputChannel) -> (samples: UnsafePointer<Float>, stride: Int)? {
        guard !isEmpty else { return nil }
        let buffer = self[channel.index(among: count)]
        guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { return nil }
        let channels = Int(Swift.max(buffer.mNumberChannels, 1))
        guard count == 1 else { return (UnsafePointer(data), channels) }
        return (UnsafePointer(data + channel.index(among: channels)), channels)
    }
}
