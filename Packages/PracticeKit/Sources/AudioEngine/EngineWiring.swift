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
    /// Reads the first channel's samples: `body` is handed them, how far
    /// apart one frame's sample is from the next, and how many frames
    /// there are. Interleaved, the first channel's span holds every
    /// channel from its first sample, so the samples are a channel count
    /// apart; deinterleaved, they are next to each other. Nil for samples
    /// that aren't floats.
    func withFirstChannel<Result>(
        _ body: (_ samples: Span<Float>, _ stride: Int, _ frames: Int) -> Result
    ) -> Result? {
        guard case .float(let samples) = channelData(0) else { return nil }
        let stride = max(self.stride, 1)
        return body(samples, stride, min(frameLength, samples.count / stride))
    }
}
