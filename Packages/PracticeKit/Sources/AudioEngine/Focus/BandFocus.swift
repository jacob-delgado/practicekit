import Foundation

/// Filters a stereo block down to one ``FocusBand``: a fourth-order
/// Butterworth high-pass at the band's low edge and a fourth-order low-pass
/// at its high edge, 24 dB an octave each side. Turning focus on or off
/// fades over a few milliseconds, so it never clicks.
///
/// Owned by the render thread: ``process(_:frames:band:)`` never allocates.
public struct BandFocus {
    /// One second-order section, transposed direct form II.
    private struct Section {
        var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
        var z1 = 0.0, z2 = 0.0

        mutating func run(_ x: Double) -> Double {
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }
    }

    /// Butterworth's two section qualities for a fourth-order filter.
    private static let qualities = [0.541_196_100_146_197, 1.306_562_964_876_376_5]
    /// Sections per channel: two high-pass then two low-pass.
    private static let perChannel = 4

    private let sampleRate: Double
    private var sections: [Section]
    private var band: FocusBand?
    /// How much of the output is filtered, 0 to 1, moving toward on or off.
    private var wet = 0.0
    private let fadeStep: Double

    /// A focus for audio at `sampleRate`, off until a band is asked for.
    public init(sampleRate: Double) {
        self.sampleRate = sampleRate
        sections = Array(repeating: Section(), count: 2 * Self.perChannel)
        fadeStep = 1 / (0.02 * sampleRate)
    }

    /// Filters the first `frames` frames of `destination` in place to
    /// `band`, or lets them through when it is nil.
    public mutating func process(_ destination: StereoDestination, frames: Int, band: FocusBand?) {
        if band != self.band { change(to: band) }
        guard band != nil || wet > 0 else { return }
        let target = band == nil ? 0.0 : 1.0
        let count = min(frames, destination.left.count, destination.right.count)
        for frame in 0..<count {
            if wet != target {
                wet = target > wet ? min(wet + fadeStep, 1) : max(wet - fadeStep, 0)
            }
            destination.left[frame] = mix(Double(destination.left[frame]), channel: 0)
            destination.right[frame] = mix(Double(destination.right[frame]), channel: 1)
        }
    }

    private mutating func mix(_ dry: Double, channel: Int) -> Float {
        var filtered = dry
        let first = channel * Self.perChannel
        for index in first..<first + Self.perChannel {
            filtered = sections[index].run(filtered)
        }
        return Float(dry + (filtered - dry) * wet)
    }

    /// Designs the sections for `band`. Starting from off clears their
    /// memory; moving between bands keeps it, so the sound runs on.
    private mutating func change(to band: FocusBand?) {
        let wasOff = self.band == nil && wet == 0
        self.band = band
        guard let band else { return }
        let low = band.range.lowerBound
        let high = min(band.range.upperBound, 0.45 * sampleRate)
        for channel in 0..<2 {
            let first = channel * Self.perChannel
            for (offset, quality) in Self.qualities.enumerated() {
                design(&sections[first + offset], highPass: true, at: low, quality: quality)
                design(&sections[first + 2 + offset], highPass: false, at: high, quality: quality)
            }
        }
        if wasOff {
            for index in sections.indices {
                sections[index].z1 = 0
                sections[index].z2 = 0
            }
        }
    }

    /// The bilinear-transform biquad of RBJ's Audio EQ Cookbook.
    private func design(
        _ section: inout Section, highPass: Bool, at frequency: Double, quality: Double
    ) {
        let omega = 2 * Double.pi * frequency / sampleRate
        let alpha = sin(omega) / (2 * quality)
        let cosine = cos(omega)
        let a0 = 1 + alpha
        let edge = highPass ? (1 + cosine) / 2 : (1 - cosine) / 2
        section.b0 = edge / a0
        section.b1 = (highPass ? -2 * edge : 2 * edge) / a0
        section.b2 = edge / a0
        section.a1 = -2 * cosine / a0
        section.a2 = (1 - alpha) / a0
    }
}
