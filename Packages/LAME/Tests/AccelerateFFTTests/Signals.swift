import FFTComparison
import Foundation
import Testing

/// A signal at LAME's scale, where full scale is 32,768, long enough for a
/// long block and for the short blocks of a granule.
struct Signal: Sendable, CustomTestStringConvertible {
    static let all: [Signal] =
        [Signal(testDescription: "silence", samples: wave { _ in 0 })] + impulses + [
            Signal(
                testDescription: "two impulses, at samples 35 and 595",
                samples: wave { time in
                    switch time {
                    case 35: 30_000
                    case 595: -20_000
                    default: 0
                    }
                }),
            Signal(
                testDescription: "a sine on one of a long block's frequencies",
                samples: wave { 20_000 * sin(2 * .pi * 37 * Double($0) / 1_024) }),
            Signal(
                testDescription: "A440 at 44.1 kHz, between them",
                samples: wave { 20_000 * sin(2 * .pi * 440 * Double($0) / 44_100) }),
            Signal(
                testDescription: "a full-scale square wave",
                samples: wave { $0 / 25 % 2 == 0 ? 32_767 : -32_768 }),
            Signal(
                testDescription: "quiet noise", samples: noise(seed: 9).samples.map { $0 / 1e7 }),
            noise(seed: 1), noise(seed: 2), noise(seed: 3),
        ]

    /// Clicks, the signal fft.c rounds worst: across the long block, and
    /// where each implementation was furthest from the exact transform,
    /// fft.c at samples 319, 547 and 575, and vDSP at 239.
    static let impulses = [0, 128, 239, 256, 319, 384, 512, 547, 575, 640, 768, 896, 1_023]
        .map { position in
            Signal(
                testDescription: "an impulse at sample \(position)",
                samples: wave { $0 == position ? 30_000 : 0 })
        }

    let testDescription: String
    let samples: [Float]

    /// Full-scale white noise, the same for the same seed.
    static func noise(seed: UInt64) -> Signal {
        var generator = SeededGenerator(seed: seed)
        return Signal(
            testDescription: "noise, seed \(seed)",
            samples: wave { _ in Double.random(in: -32_768..<32_768, using: &generator) })
    }

    private static func wave(_ sample: (Int) -> Double) -> [Float] {
        (0..<fft_comparison_long_length).map { Float(sample($0)) }
    }
}

/// Two channels for a transform: the signal in `channel`, and other noise
/// in the other one, which the transform must not read.
struct Input: Sendable, CustomTestStringConvertible {
    /// Each signal in LAME's left channel, 0, and in its right, 1.
    static let all = Signal.all.flatMap { signal in
        [Input(signal, channel: 0), Input(signal, channel: 1)]
    }

    let samples: [Float]
    let channel: Int32
    let testDescription: String
    private let left: [Float]
    private let right: [Float]

    init(_ signal: Signal, channel: Int32) {
        let other = Signal.noise(seed: 1_000).samples
        samples = signal.samples
        self.channel = channel
        testDescription = "\(signal.testDescription), \(channel == 0 ? "left" : "right")"
        left = channel == 0 ? signal.samples : other
        right = channel == 0 ? other : signal.samples
    }

    func longBlock(by implementation: FFTImplementation) -> [Float] {
        var transform = [Float](repeating: .nan, count: fft_comparison_long_length)
        fft_comparison_long(implementation, left, right, channel, &transform)
        return transform
    }

    func shortBlocks(by implementation: FFTImplementation) -> [Float] {
        let count = fft_comparison_short_blocks * fft_comparison_short_length
        var transforms = [Float](repeating: .nan, count: count)
        fft_comparison_short(implementation, left, right, channel, &transforms)
        return transforms
    }
}

/// init_fft's windows, as an implementation sets them up: the long
/// block's, and the first half of the short blocks', which mirror it.
struct Windows {
    let long: [Float]
    let shortHalf: [Float]

    /// The short blocks' whole window.
    var short: [Float] { shortHalf + shortHalf.reversed() }

    init(by implementation: FFTImplementation) {
        var long = [Float](repeating: .nan, count: fft_comparison_long_length)
        var shortHalf = [Float](repeating: .nan, count: fft_comparison_short_length / 2)
        fft_comparison_windows(implementation, &long, &shortHalf)
        self.long = long
        self.shortHalf = shortHalf
    }
}

/// SplitMix64: a seed replays the same numbers on every Mac and every
/// run, where the system's generator never does.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
