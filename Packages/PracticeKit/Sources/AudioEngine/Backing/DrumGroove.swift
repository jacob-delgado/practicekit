import Foundation

/// A drum groove to play along with, one bar long, synthesized (a swept
/// sine kick, a noise-and-tone snare, a short noise hi-hat). Played as a
/// loop of exactly one bar, it keeps time with no drift.
public enum DrumGroove {
    /// A drum.
    public enum Drum: Sendable {
        case kick, snare, hat
    }

    /// One hit: which drum, on which step of the bar's grid.
    public struct Hit: Equatable, Sendable {
        /// The drum hit.
        public let drum: Drum
        /// Where in the bar, counted in the style's ``Style/steps``.
        public let step: Int
    }

    /// A groove's feel, in 4/4.
    public enum Style: String, CaseIterable, Identifiable, Sendable {
        /// Eighth-note hi-hats, kick on 1 and 3 (and the "and" of 3), snare
        /// on 2 and 4.
        case rock = "Rock"
        /// The snare on 3 only: the same tempo feels half as fast.
        case halfTime = "Half Time"
        /// Swung eighths: each beat split long-short in thirds.
        case shuffle = "Shuffle"

        /// The style itself, for SwiftUI lists.
        public var id: Self { self }

        /// Steps in the bar's grid: sixteenths, or eighth-note triplets
        /// for the shuffle.
        public var steps: Int { self == .shuffle ? 12 : 16 }

        /// The bar's hits.
        public var hits: [Hit] {
            switch self {
            case .rock:
                return Self.hits(.kick, [0, 8, 10]) + Self.hits(.snare, [4, 12])
                    + Self.hits(.hat, Array(stride(from: 0, to: 16, by: 2)))
            case .halfTime:
                return Self.hits(.kick, [0, 6]) + Self.hits(.snare, [8])
                    + Self.hits(.hat, Array(stride(from: 0, to: 16, by: 2)))
            case .shuffle:
                return Self.hits(.kick, [0, 6]) + Self.hits(.snare, [3, 9])
                    + Self.hits(.hat, [0, 2, 3, 5, 6, 8, 9, 11])
            }
        }

        private static func hits(_ drum: Drum, _ steps: [Int]) -> [Hit] {
            steps.map { Hit(drum: drum, step: $0) }
        }
    }

    /// One bar of `style` at `bpm` in 4/4: exactly the bar's length in
    /// whole frames, each hit's tail wrapping round to the start so the loop
    /// has no seam. Peaks at 0.9.
    public static func samples(style: Style, bpm: Double, sampleRate: Double) -> [Float] {
        let frames = Int((60 / bpm * 4 * sampleRate).rounded())
        var bar = [Float](repeating: 0, count: frames)
        var noise = Noise()
        for hit in style.hits {
            let start = Int((Double(hit.step) * Double(frames) / Double(style.steps)).rounded())
            let sound = Self.sound(of: hit.drum, sampleRate: sampleRate, noise: &noise)
            for (offset, sample) in sound.enumerated() {
                bar[(start + offset) % frames] += sample
            }
        }
        let peak = bar.map(abs).max() ?? 0
        return peak > 0.9 ? bar.map { $0 * 0.9 / peak } : bar
    }

    private static func sound(of drum: Drum, sampleRate: Double, noise: inout Noise) -> [Float] {
        switch drum {
        case .kick:
            // A sine falling from 110 to 45 Hz, fading over a quarter second.
            var phase = 0.0
            return (0..<Int(sampleRate * 0.35)).map { frame in
                let time = Double(frame) / sampleRate
                phase += 2 * Double.pi * (45 + 65 * exp(-time / 0.04)) / sampleRate
                return Float(0.9 * sin(phase) * exp(-time / 0.12))
            }
        case .snare:
            return (0..<Int(sampleRate * 0.25)).map { frame in
                let time = Double(frame) / sampleRate
                let body = 0.35 * sin(2 * Double.pi * 185 * time) * exp(-time / 0.04)
                return Float(body + 0.45 * noise.next() * exp(-time / 0.07))
            }
        case .hat:
            // Noise with its lows taken out (each sample less the last).
            var last = 0.0
            return (0..<Int(sampleRate * 0.06)).map { frame in
                let time = Double(frame) / sampleRate
                let sample = noise.next()
                defer { last = sample }
                return Float(0.25 * (sample - last) * exp(-time / 0.015))
            }
        }
    }

    /// Seeded noise from -1 to 1, so a groove sounds the same every time.
    private struct Noise {
        private var state: UInt64 = 0x9E37_79B9_7F4A_7C15

        mutating func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53) * 2 - 1
        }
    }
}
