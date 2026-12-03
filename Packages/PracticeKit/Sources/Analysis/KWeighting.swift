import Accelerate
import Foundation

/// The K-weighting pre-filter of ITU-R BS.1770: a high shelf (+4 dB above
/// ~1.7 kHz, for the head's effect) followed by a high-pass (~38 Hz).
///
/// The standard publishes coefficients for 48 kHz only. These are designed for
/// any rate by bilinear transform from the analog prototypes, as libebur128
/// does; at 48 kHz they reproduce the published coefficients to six places.
enum KWeighting {
    /// Filters one channel.
    static func apply(to samples: [Float], sampleRate: Double) -> [Float] {
        guard
            var filter = vDSP.Biquad(
                coefficients: shelf(sampleRate) + highPass(sampleRate), channelCount: 1,
                sectionCount: 2, ofType: Float.self)
        else { return samples }
        return filter.apply(input: samples)
    }

    /// Stage 1, the high shelf: b0, b1, b2, a1, a2 (a0 = 1), as vDSP wants.
    private static func shelf(_ sampleRate: Double) -> [Double] {
        let frequency = 1681.974450955533
        let quality = 0.7071752369554196
        let gainDB = 3.999843853973347
        let k = tan(Double.pi * frequency / sampleRate)
        let high = pow(10, gainDB / 20)
        let band = pow(high, 0.4996667741545416)
        let norm = 1 + k / quality + k * k
        return [
            (high + band * k / quality + k * k) / norm, 2 * (k * k - high) / norm,
            (high - band * k / quality + k * k) / norm,
            2 * (k * k - 1) / norm, (1 - k / quality + k * k) / norm,
        ]
    }

    /// Stage 2, the high-pass.
    private static func highPass(_ sampleRate: Double) -> [Double] {
        let frequency = 38.13547087602444
        let quality = 0.5003270373238773
        let k = tan(Double.pi * frequency / sampleRate)
        let norm = 1 + k / quality + k * k
        return [1, -2, 1, 2 * (k * k - 1) / norm, (1 - k / quality + k * k) / norm]
    }
}
