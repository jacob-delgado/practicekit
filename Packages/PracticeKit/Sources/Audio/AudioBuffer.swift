/// Decoded audio in memory: one array of samples per channel, all the same
/// length, at one sample rate.
public struct AudioBuffer: Sendable {
    /// Samples per channel, in the range -1...1 at full scale.
    public let channels: [[Float]]
    /// Samples per second.
    public let sampleRate: Double

    /// A buffer of the given channels; every channel must be the same length.
    public init(channels: [[Float]], sampleRate: Double) {
        self.channels = channels
        self.sampleRate = sampleRate
    }

    /// Samples per channel.
    public var frameCount: Int { channels.first?.count ?? 0 }
}
