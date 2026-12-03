import Analysis
import Audio
import Foundation

/// Synthesized musical test signals: chords and click tracks with exactly
/// known tuning and tempo.
enum MusicSignals {
    /// An A major chord (A3, C#4, E4) with a few harmonics, every note shifted
    /// by `cents` from equal temperament at A440.
    static func chord(
        cents: Double, seconds: Double = 6, sampleRate: Double = 44_100
    ) -> AudioSamples {
        let shift = pow(2, cents / 1_200)
        let notes = [220.0, 277.18263, 329.62756].map { $0 * shift }
        let count = Int(seconds * sampleRate)
        let wave = (0..<count).map { index -> Float in
            let time = Double(index) / sampleRate
            var sample = 0.0
            for note in notes {
                for harmonic in 1...4 {
                    sample += sin(2 * .pi * note * Double(harmonic) * time) / Double(harmonic * 6)
                }
            }
            return Float(sample * 0.5)
        }
        return AudioSamples(channels: [wave, wave], sampleRate: sampleRate)
    }

    /// Short noise-burst clicks at `bpm`, the way a drum track's onsets look
    /// to an onset detector, with every fourth beat louder.
    static func clicks(
        bpm: Double, seconds: Double = 20, sampleRate: Double = 44_100
    ) -> AudioSamples {
        let count = Int(seconds * sampleRate)
        let interval = 60 / bpm * sampleRate
        let clickLength = Int(0.02 * sampleRate)
        var generator = SeededGenerator(seed: 7)
        var wave = [Float](repeating: 0, count: count)
        var beat = 0
        var start = 0.0
        while Int(start) + clickLength < count {
            let accent: Float = beat % 4 == 0 ? 0.9 : 0.5
            for offset in 0..<clickLength {
                let decay = Float(1 - Double(offset) / Double(clickLength))
                wave[Int(start) + offset] =
                    accent * decay * Float.random(in: -1...1, using: &generator)
            }
            beat += 1
            start += interval
        }
        return AudioSamples(channels: [wave], sampleRate: sampleRate)
    }
}

/// A deterministic random source, so a click track is the same every run.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state
    }
}
