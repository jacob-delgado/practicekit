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

extension AVReadOnlyAudioPCMBuffer {
    /// Reads `channel`'s samples (0 for an interface's input 1), or the
    /// last channel's for one past it, as a microphone has one: `body` is
    /// handed them, how far apart one frame's sample is from the next, and
    /// how many frames there are. Interleaved, the channel's span holds
    /// every channel from the channel's first sample, so the samples are a
    /// channel count apart; deinterleaved, they are next to each other.
    /// Nil for samples that aren't floats.
    func withChannel<Result>(
        _ channel: Int, _ body: (_ samples: Span<Float>, _ stride: Int, _ frames: Int) -> Result
    ) -> Result? {
        let channel = min(max(channel, 0), max(Int(format.channelCount) - 1, 0))
        guard case .float(let samples) = channelData(channel) else { return nil }
        let stride = max(self.stride, 1)
        return body(samples, stride, min(frameLength, (samples.count + stride - 1) / stride))
    }
}

extension UnsafeMutableAudioBufferListPointer {
    /// `channel`'s samples in the list (0 for an interface's input 1), or
    /// the last channel's for one past it, and how far apart one frame's
    /// sample is from the next: a buffer of its own, deinterleaved, or
    /// its place in the one buffer, interleaved. Nil with no samples.
    /// Reads no more than the list, so a render or input thread may call
    /// it.
    func floats(ofChannel channel: Int) -> (samples: UnsafePointer<Float>, stride: Int)? {
        guard let last = indices.last else { return nil }
        let buffer = self[Swift.min(Swift.max(channel, 0), last)]
        guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { return nil }
        let channels = Int(Swift.max(buffer.mNumberChannels, 1))
        guard count == 1 else { return (UnsafePointer(data), channels) }
        return (UnsafePointer(data + Swift.min(Swift.max(channel, 0), channels - 1)), channels)
    }
}
