import Foundation

/// A plucked string, made with the Karplus-Strong method (Karplus and
/// Strong, 1983) so no recorded audio is needed: a burst of noise
/// circulating in a loop a period long, softened each time round. Every
/// plucked sound the app makes comes from here: the tuner's reference
/// strings, Learn's and the Quiz's notes and chords, and the backing
/// loops.
///
/// A period is rarely a whole number of samples, and the softening, an
/// average of each sample and the one before, delays the loop by half a
/// sample more. A loop rounded to whole samples is up to half a sample
/// off, which sounds several cents off, more the higher the note: about
/// 15 at the high E's 15th fret at 44.1 kHz. So the loop is tuned to the
/// fraction left over with a first-order allpass filter (Jaffe and Smith,
/// 1983), whose delay at the note's frequency is set exactly.
///
/// A pluck ends damped, as a hand mutes a string: over its last 50 ms
/// it dies away to silence. Cut while it rang, every reference, lesson
/// and scale note ended with a click.
package enum PluckedString {
    /// `frames` of a string plucked at `hertz`, its noise seeded by `seed`
    /// so the same pluck sounds the same each time it is made, damped
    /// over its last 50 ms (half, if shorter than 100 ms).
    package static func samples(
        hertz: Double, sampleRate: Double, frames: Int, seed: Int
    ) -> [Float] {
        let tuning = LoopTuning(hertz: hertz, sampleRate: sampleRate)
        var ring = noise(count: tuning.wholeSamples, seed: seed)
        var softening = Float(0)
        var allpass = (input: Float(0), output: Float(0))
        var samples = [Float](repeating: 0, count: max(frames, 0))
        for frame in samples.indices {
            let index = frame % tuning.wholeSamples
            let sample = ring[index]
            samples[frame] = sample
            let softened = 0.5 * (sample + softening)
            softening = sample
            let tuned =
                tuning.coefficient * softened + allpass.input - tuning.coefficient * allpass.output
            allpass = (softened, tuned)
            ring[index] = 0.996 * tuned
        }
        damp(&samples, over: min(Int(sampleRate / 20), samples.count / 2))
        return samples
    }

    /// Fades the last `frames` of `samples` to silence along a raised
    /// cosine, which starts and ends with no corner a click could come
    /// from.
    private static func damp(_ samples: inout [Float], over frames: Int) {
        guard frames > 0 else { return }
        let start = samples.count - frames
        for step in 1...frames {
            let gain = 0.5 * (1 + cos(Double.pi * Double(step) / Double(frames)))
            samples[start + step - 1] *= Float(gain)
        }
    }

    /// `count` samples of noise between -0.5 and 0.5, the same for the same
    /// `seed`.
    private static func noise(count: Int, seed: Int) -> [Float] {
        var state =
            UInt64(bitPattern: Int64(seed)) &* 6_364_136_223_846_793_005
            &+ 1_442_695_040_888_963_407
        return (0..<count).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Float((state >> 40) & 0xFFFF) / 65_535 - 0.5
        }
    }
}

/// How the loop is a period long: a whole number of samples, the
/// softening's half sample, and the allpass's fraction, kept between a
/// tenth and one and a tenth of a sample, where its delay holds steadiest
/// across a string's overtones.
private struct LoopTuning {
    let wholeSamples: Int
    let coefficient: Float

    init(hertz: Double, sampleRate: Double) {
        let period = sampleRate / max(hertz, 1)
        wholeSamples = max(2, Int((period - 0.6).rounded(.down)))
        let fraction = period - 0.5 - Double(wholeSamples)
        // The coefficient whose phase delay at the note's frequency is
        // `fraction` exactly, not only at low frequencies.
        let radians = 2 * Double.pi * hertz / sampleRate
        coefficient = Float(sin(radians * (1 - fraction) / 2) / sin(radians * (1 + fraction) / 2))
    }
}
