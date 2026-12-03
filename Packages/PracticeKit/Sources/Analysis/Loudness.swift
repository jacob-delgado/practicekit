import Audio
import Foundation

/// Perceived loudness in LUFS (loudness units relative to full scale), as
/// EBU R128 and ITU-R BS.1770 define it. Practice mixes are matched to one
/// loudness so switching between them never jumps in volume.
public struct Loudness: Equatable, Sendable {
    /// The loudness in LUFS; -23 is the broadcast reference, streaming services
    /// sit near -14.
    public let value: Double

    /// A loudness of `value` LUFS.
    public init(_ value: Double) {
        self.value = value
    }

    /// The gated integrated loudness of a whole buffer (BS.1770-4), or nil
    /// when nothing in it is loud enough to measure: silence, or a buffer
    /// shorter than one 400 ms block.
    public static func integrated(of buffer: AudioSamples) -> Loudness? {
        let blocks = blockPowers(of: buffer)
        let audible = blocks.filter { level($0) > absoluteGate }
        guard !audible.isEmpty else { return nil }
        let relativeGate = level(mean(audible)) - relativeGateOffset
        let gated = audible.filter { level($0) > relativeGate }
        return Loudness(level(mean(gated)))
    }

    private static let blockSeconds = 0.4
    private static let stepSeconds = 0.1
    private static let absoluteGate = -70.0
    private static let relativeGateOffset = 10.0

    /// Loudness of a summed mean-square power.
    private static func level(_ power: Double) -> Double {
        -0.691 + 10 * log10(power)
    }

    private static func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }

    /// The summed mean-square power of the K-weighted channels in each 400 ms
    /// block, blocks overlapping by 75%. Every channel weighs 1, which is
    /// right for mono and stereo (BS.1770 weights only surround channels).
    private static func blockPowers(of buffer: AudioSamples) -> [Double] {
        let blockLength = Int(blockSeconds * buffer.sampleRate)
        let step = Int(stepSeconds * buffer.sampleRate)
        guard blockLength > 0, buffer.frameCount >= blockLength else { return [] }
        let blockCount = (buffer.frameCount - blockLength) / step + 1
        let sums = buffer.channels.map {
            runningSquares(KWeighting.apply(to: $0, sampleRate: buffer.sampleRate))
        }
        return (0..<blockCount).map { block in
            let start = block * step
            let energy = sums.reduce(0) { $0 + $1[start + blockLength] - $1[start] }
            return energy / Double(blockLength)
        }
    }

    /// Prefix sums of squares, so any block's energy is one subtraction.
    private static func runningSquares(_ samples: [Float]) -> [Double] {
        var sums = [Double](repeating: 0, count: samples.count + 1)
        for (index, sample) in samples.enumerated() {
            sums[index + 1] = sums[index] + Double(sample) * Double(sample)
        }
        return sums
    }
}
