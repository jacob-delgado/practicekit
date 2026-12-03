import Audio

/// The shape of a song for the waveform display: the largest absolute
/// sample, across all channels, in each of a fixed number of time buckets.
public struct WaveformPeaks: Equatable, Sendable {
    /// One peak per bucket, 0...1 at full scale, in time order.
    public let values: [Float]

    /// Peaks of `buffer` in `buckets` equal slices; leftover samples join the
    /// last slice. A buffer with fewer samples than buckets gets one bucket per
    /// sample.
    public init(of buffer: AudioSamples, buckets: Int) {
        let frames = buffer.frameCount
        guard frames > 0, buckets > 0 else {
            values = []
            return
        }
        let count = min(buckets, frames)
        let size = frames / count
        values = (0..<count).map { bucket in
            let start = bucket * size
            let end = bucket == count - 1 ? frames : start + size
            return buffer.channels.reduce(Float(0)) { peak, channel in
                channel[start..<end].reduce(peak) { max($0, abs($1)) }
            }
        }
    }
}
