import Accelerate
import Audio
import Foundation

/// The true-peak level of audio in dBTP: how high its waveform rises
/// between samples as well as at them, as ITU-R BS.1770-4 (Annex 2)
/// measures it. A sample peak can read a few decibels under the waveform
/// a player or an encoder rebuilds, which then clips.
public struct TruePeak: Comparable, Sendable {
    /// The level in dBTP, decibels relative to full scale; 0 is full
    /// scale.
    public let value: Double

    /// A true peak of `value` dBTP.
    public init(_ value: Double) {
        self.value = value
    }

    /// The true peak of a whole buffer, its loudest channel's; nil for
    /// silence or an empty buffer.
    public init?(of buffer: AudioSamples) {
        guard let loudest = Self.framePeaks(of: buffer).max(), loudest > 0 else { return nil }
        self.init(20 * log10(Double(loudest)))
    }

    /// Whether `lhs` is the lower level.
    public static func < (lhs: TruePeak, rhs: TruePeak) -> Bool {
        lhs.value < rhs.value
    }

    /// Each frame's peak, as a linear amplitude (1 at full scale), the
    /// loudest of its channels': the frame's own samples, and every point
    /// between samples that the oversampling filter rebuilds from it. A gain
    /// of `ceiling / peak` on every frame from one before a point to the
    /// frame the point falls on brings that point down to `ceiling`.
    package static func framePeaks(of buffer: AudioSamples) -> [Float] {
        let frames = buffer.frameCount
        guard frames > 0 else { return [] }
        var peaks = [Float](repeating: 0, count: frames)
        var between = [Float](repeating: 0, count: frames + taps - 1)
        for channel in buffer.channels {
            peaks = vDSP.maximum(peaks, vDSP.absolute(channel))
            between = vDSP.maximum(between, pointsBetweenSamples(of: channel))
        }
        // A point at `index` is rebuilt from the frames `index - taps + 1`
        // through `index`, so each frame reaches the points of the `taps`
        // from it on.
        let reached = slidingMaximum(of: between, window: taps)
        return vDSP.maximum(peaks, reached)
    }

    /// The filter's length per phase.
    private static let taps = 12

    /// The magnitude of the waveform rebuilt at four points per sample, the
    /// louder at each frame: point `index` of each phase is rebuilt from
    /// the samples `index - 11` through `index`, as though silence lay
    /// before and after them.
    private static func pointsBetweenSamples(of channel: [Float]) -> [Float] {
        let edge = [Float](repeating: 0, count: taps - 1)
        // vDSP's convolution leaves out the last full overlap: one more zero
        // keeps the last point.
        let padded = edge + channel + edge + [0]
        var loudest = [Float](repeating: 0, count: channel.count + taps - 1)
        for phase in phases {
            loudest = vDSP.maximum(
                loudest, vDSP.absolute(vDSP.convolve(padded, withKernel: phase)))
        }
        return loudest
    }

    /// The largest of each `window` values from each index on.
    private static func slidingMaximum(of values: [Float], window: Int) -> [Float] {
        let count = values.count - window + 1
        var result = [Float](repeating: 0, count: count)
        values.withUnsafeBufferPointer { source in
            result.withUnsafeMutableBufferPointer { destination in
                guard let input = source.baseAddress, let output = destination.baseAddress
                else { return }
                vDSP_vswmax(input, 1, output, 1, vDSP_Length(count), vDSP_Length(window))
            }
        }
        return result
    }

    /// BS.1770-4 Annex 2's 48-tap interpolating filter for 4x oversampling,
    /// as its four phases of 12 taps, to the digit the standard prints.
    /// Four times the rate it was given at 48 kHz, so 4x at 44.1 kHz, the
    /// rate of a song's tracks, too: the standard asks for at least 192 kHz,
    /// and prefers more.
    private static let phases: [[Float]] = [
        [
            0.0017089843750, 0.0109863281250, -0.0196533203125, 0.0332031250000,
            -0.0594482421875, 0.1373291015625, 0.9721679687500, -0.1022949218750,
            0.0476074218750, -0.0266113281250, 0.0148925781250, -0.0083007812500,
        ],
        [
            -0.0291748046875, 0.0292968750000, -0.0517578125000, 0.0891113281250,
            -0.1665039062500, 0.4650878906250, 0.7797851562500, -0.2003173828125,
            0.1015625000000, -0.0582275390625, 0.0330810546875, -0.0189208984375,
        ],
        [
            -0.0189208984375, 0.0330810546875, -0.0582275390625, 0.1015625000000,
            -0.2003173828125, 0.7797851562500, 0.4650878906250, -0.1665039062500,
            0.0891113281250, -0.0517578125000, 0.0292968750000, -0.0291748046875,
        ],
        [
            -0.0083007812500, 0.0148925781250, -0.0266113281250, 0.0476074218750,
            -0.1022949218750, 0.9721679687500, 0.1373291015625, -0.0594482421875,
            0.0332031250000, -0.0196533203125, 0.0109863281250, 0.0017089843750,
        ],
    ]
}
