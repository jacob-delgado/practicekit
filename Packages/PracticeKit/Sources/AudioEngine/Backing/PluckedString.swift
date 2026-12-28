/// A plucked string, made with the Karplus-Strong method (Karplus and
/// Strong, 1983) so no recorded audio is needed: a burst of noise
/// circulating in a loop a period long, softened each time round. Every
/// plucked sound the app makes comes from here: the tuner's reference
/// strings, Learn's and the Quiz's notes and chords, and the backing
/// loops.
package enum PluckedString {
    /// `frames` of a string plucked at `hertz`, its noise seeded by `seed`
    /// so the same pluck sounds the same each time it is made.
    package static func samples(
        hertz: Double, sampleRate: Double, frames: Int, seed: Int
    ) -> [Float] {
        let period = max(2, Int((sampleRate / hertz).rounded()))
        var state = UInt64(bitPattern: Int64(seed)) &* 6_364_136_223_846_793_005
            &+ 1_442_695_040_888_963_407
        var ring = (0..<period).map { _ -> Float in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Float((state >> 40) & 0xFFFF) / 65_535 - 0.5
        }
        var samples = [Float](repeating: 0, count: max(frames, 0))
        for frame in samples.indices {
            let index = frame % period
            let sample = ring[index]
            samples[frame] = sample
            ring[index] = 0.996 * 0.5 * (sample + ring[(index + 1) % period])
        }
        return samples
    }
}
