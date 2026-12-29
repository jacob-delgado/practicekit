import Accelerate
import Audio
import Foundation

/// The true-peak level of audio in dBTP: how high its waveform rises
/// between samples as well as at them, as ITU-R BS.1770-4 (Annex 2)
/// measures it. A sample peak can read decibels under the waveform a
/// player or an encoder rebuilds, which can then clip.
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
        let loudest = Self.loudest(of: buffer)
        guard loudest > 0 else { return nil }
        self.init(20 * log10(Double(loudest)))
    }

    /// The loudest frame peak of `buffer` (``framePeaks(of:)``), as a
    /// linear amplitude; 0 for silence or an empty buffer.
    package static func loudest(of buffer: AudioSamples) -> Float {
        var meter = BlockMeter(of: buffer)
        var loudest: Float = 0
        for block in meter.blocks {
            loudest = max(loudest, vDSP.maximum(meter.framePeaks(in: block)))
        }
        return loudest
    }

    /// Whether `lhs` is the lower level.
    public static func < (lhs: TruePeak, rhs: TruePeak) -> Bool {
        lhs.value < rhs.value
    }

    /// Each frame's peak, as a linear amplitude (1 at full scale), the
    /// loudest of its channels': the frame's own samples, and every point
    /// between samples that the oversampling filter rebuilds from it. A
    /// point lies between two frames and is rebuilt from the 12 around
    /// it, six either side, so a gain of `ceiling / peak` brings it down
    /// to `ceiling` only when that gain is the same on all 12.
    package static func framePeaks(of buffer: AudioSamples) -> [Float] {
        var meter = BlockMeter(of: buffer)
        var peaks = [Float]()
        peaks.reserveCapacity(buffer.frameCount)
        for block in meter.blocks {
            peaks += meter.framePeaks(in: block)
        }
        return peaks
    }

    /// The filter's length per phase.
    private static let taps = 12

    /// Measures frame peaks a block of frames at a time in one buffer it
    /// reuses, so measuring a song takes the memory of a block, not of
    /// copies of the song.
    private struct BlockMeter {
        private static let blockFrames = 65_536
        /// How far the filter reaches past a frame, either side.
        private static let reach = taps - 1

        private let channels: [[Float]]
        private let frameCount: Int
        private let longestBlock: Int
        /// One block's work, in four parts: its frames and the `reach`
        /// either side the filter rebuilds points from (silence past
        /// either end of the audio); one phase's points; the loudest point
        /// at each place; and the block's frame peaks.
        private var scratch: [Float]

        init(of buffer: AudioSamples) {
            channels = buffer.channels
            frameCount = buffer.frameCount
            longestBlock = min(frameCount, Self.blockFrames)
            scratch = [Float](repeating: 0, count: 4 * (longestBlock + Self.reach))
        }

        /// The blocks of frames that cover the audio, in order.
        var blocks: [Range<Int>] {
            stride(from: 0, to: frameCount, by: Self.blockFrames).map { start in
                start..<min(frameCount, start + Self.blockFrames)
            }
        }

        /// The frame peaks of `block`, one for each of its frames.
        mutating func framePeaks(in block: Range<Int>) -> ArraySlice<Float> {
            let pointCount = block.count + Self.reach
            let between = 2 * longestBlock + 3 * Self.reach
            let peaks = between + longestBlock + Self.reach
            let channels = channels
            let frameCount = frameCount
            scratch.withUnsafeMutableBufferPointer { all in
                let window = UnsafeMutableBufferPointer(
                    rebasing: all[0..<(pointCount + Self.reach)])
                var points = UnsafeMutableBufferPointer(
                    rebasing: all[window.count..<(window.count + pointCount)])
                let loudest = UnsafeMutableBufferPointer(
                    rebasing: all[between..<(between + pointCount)])
                let blockPeaks = UnsafeMutableBufferPointer(
                    rebasing: all[peaks..<(peaks + block.count)])
                loudest.update(repeating: 0)
                blockPeaks.update(repeating: 0)
                for channel in channels {
                    Self.loudestMagnitudes(of: channel[block], into: blockPeaks)
                    Self.fill(window, from: channel, of: frameCount, around: block)
                    for phase in phases {
                        vDSP.convolve(window, withKernel: phase, result: &points)
                        Self.loudestMagnitudes(of: points, into: loudest)
                    }
                }
                // A point at `index` is rebuilt from the frames
                // `index - reach` through `index`, so each frame reaches
                // the points of the `taps` from it on.
                Self.slidingMaximum(of: loudest, window: taps, into: points)
                Self.loudestMagnitudes(
                    of: UnsafeMutableBufferPointer(rebasing: points[..<block.count]),
                    into: blockPeaks)
            }
            return scratch[peaks..<(peaks + block.count)]
        }

        /// Copies `block` of `channel`, `frameCount` frames long, into
        /// `window`, with the `reach` frames either side, silence where
        /// they fall past the audio.
        private static func fill(
            _ window: UnsafeMutableBufferPointer<Float>, from channel: [Float], of frameCount: Int,
            around block: Range<Int>
        ) {
            window.update(repeating: 0)
            let wanted = (block.lowerBound - reach)..<(block.upperBound + reach)
            let present = wanted.clamped(to: 0..<frameCount)
            let offset = present.lowerBound - wanted.lowerBound
            _ = UnsafeMutableBufferPointer(rebasing: window[offset..<(offset + present.count)])
                .update(fromContentsOf: channel[present])
        }

        /// Raises each of `loudest` to the magnitude of the value at the
        /// same place in `values`, where that is louder.
        private static func loudestMagnitudes(
            of values: some AccelerateBuffer<Float>, into loudest: UnsafeMutableBufferPointer<Float>
        ) {
            values.withUnsafeBufferPointer { values in
                guard let input = values.baseAddress, let output = loudest.baseAddress else {
                    return
                }
                vDSP_vmaxmg(output, 1, input, 1, output, 1, vDSP_Length(values.count))
            }
        }

        /// The largest of each `window` values from each index on, into
        /// the start of `result`.
        private static func slidingMaximum(
            of values: UnsafeMutableBufferPointer<Float>, window: Int,
            into result: UnsafeMutableBufferPointer<Float>
        ) {
            guard let input = values.baseAddress, let output = result.baseAddress else { return }
            let count = values.count - window + 1
            vDSP_vswmax(input, 1, output, 1, vDSP_Length(count), vDSP_Length(window))
        }
    }

    /// BS.1770-4 Annex 2's 48-tap interpolating filter for 4x oversampling,
    /// as its four phases of 12 taps, to the digit the standard prints.
    /// It is given for 48 kHz, and used at a song's 44.1 kHz too, so there
    /// it oversamples to 176.4 kHz, and its band ends near 18 kHz. Measured
    /// there, it reads EBU Tech 3341's true-peak cases within -0.30 and
    /// +0.05 dB, steady tones within +0.22 dB (its middle phases' ripple)
    /// and -0.02 dB, and music about 0.3 dB under the waveform an ideal
    /// player rebuilds, more where it is loud above 18 kHz.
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
