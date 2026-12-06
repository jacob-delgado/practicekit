import Accelerate
import Audio

/// The shape of a song for the waveform display: the largest absolute
/// sample, across all channels, in each of a fixed number of time buckets.
public struct WaveformPeaks: Equatable, Sendable {
    /// One peak per bucket, 0...1 at full scale, in time order.
    public let values: [Float]

    /// Peaks of `buffer` in `buckets` slices as even as whole samples allow.
    /// A buffer with fewer samples than buckets gets one bucket per sample.
    public init(of buffer: AudioSamples, buckets: Int) {
        let frames = buffer.frameCount
        guard frames > 0, buckets > 0 else {
            values = []
            return
        }
        values = Self.slices(of: frames, into: buckets).map { slice in
            buffer.channels.reduce(Float(0)) { peak, channel in
                max(peak, Self.largestMagnitude(of: channel, in: slice))
            }
        }
    }

    /// Peaks in `buckets` from finer peaks of the same length (each stem's,
    /// say), without reading the samples again: the largest of each group
    /// of fine buckets, across all of them. Fine peaks fewer than `buckets`
    /// are kept one for one.
    public init(combining fine: [[Float]], into buckets: Int) {
        let count = fine.map(\.count).min() ?? 0
        guard count > 0, buckets > 0 else {
            values = []
            return
        }
        values = Self.slices(of: count, into: buckets).map { slice in
            fine.reduce(Float(0)) { peak, peaks in
                max(peak, Self.largestMagnitude(of: peaks, in: slice))
            }
        }
    }

    /// `count` items in `buckets` slices whose edges fall where they would
    /// in proportion, rounded down: slices of slices then line up with the
    /// coarser slices, so combined peaks are the peaks of every sample. One
    /// slice per item when there are fewer items than buckets.
    private static func slices(of count: Int, into buckets: Int) -> [Range<Int>] {
        let sliceCount = min(buckets, count)
        return (0..<sliceCount).map { slice in
            slice * count / sliceCount..<(slice + 1) * count / sliceCount
        }
    }

    /// The largest absolute value in `range` of `values`.
    private static func largestMagnitude(of values: [Float], in range: Range<Int>) -> Float {
        guard !range.isEmpty, range.upperBound <= values.count else { return 0 }
        var largest: Float = 0
        values.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            vDSP_maxmgv(base + range.lowerBound, 1, &largest, vDSP_Length(range.count))
        }
        return largest
    }
}
