import FFTComparison
import Foundation
import Testing

/// AccelerateFFT, which the app's LAME builds in place of fft.c, against
/// fft.c itself: the same windows, bit for bit, and the same transforms,
/// to within the rounding of either.
struct AccelerateFFTTests {
    @Test func theWindowsAreFFTcsBitForBit() {
        // Arrange
        let longLength = fft_comparison_long_length
        let halfShortLength = fft_comparison_short_length / 2
        var lameLong = [Float](repeating: .nan, count: longLength)
        var lameShort = [Float](repeating: .nan, count: halfShortLength)
        var accelerateLong = [Float](repeating: .nan, count: longLength)
        var accelerateShort = [Float](repeating: .nan, count: halfShortLength)

        // Act
        fft_comparison_windows(.LAME, &lameLong, &lameShort)
        fft_comparison_windows(.accelerate, &accelerateLong, &accelerateShort)

        // Assert
        #expect(accelerateLong.map(\.bitPattern) == lameLong.map(\.bitPattern))
        #expect(accelerateShort.map(\.bitPattern) == lameShort.map(\.bitPattern))
    }

    @Test(arguments: Signal.all, Input.channels)
    func theLongBlocksTransformIsFFTcs(signal: Signal, channel: Int32) {
        // Arrange
        let input = Input(signal, channel: channel)
        let expected = input.longBlock(by: .LAME)

        // Act
        let transform = input.longBlock(by: .accelerate)

        // Assert
        let allowed = Self.tolerance(of: input.samples[...])
        #expect(Self.largestDifference(transform[...], expected[...]) <= allowed)
    }

    @Test(arguments: Signal.all, Input.channels)
    func theShortBlocksTransformsAreFFTcs(signal: Signal, channel: Int32) {
        // Arrange
        let input = Input(signal, channel: channel)
        let expected = input.shortBlocks(by: .LAME)
        let length = fft_comparison_short_length

        // Act
        let transforms = input.shortBlocks(by: .accelerate)

        // Assert: each block, from a third of a granule (192 samples) on
        for block in 0..<fft_comparison_short_blocks {
            let numbers = block * length..<(block + 1) * length
            let start = 192 * (block + 1)
            let allowed = Self.tolerance(of: input.samples[start..<start + length])
            #expect(
                Self.largestDifference(transforms[numbers], expected[numbers]) <= allowed,
                "block \(block)")
        }
    }

    @Test func encodersTransformingAtOnceEachGetTheirOwnTransform() async {
        // Arrange: more encoders than threads can run at once
        let inputs = (1...64).map { Input(.noise(seed: UInt64($0)), channel: 0) }
        let expected = inputs.map { $0.longBlock(by: .LAME) }

        // Act
        let transforms = await withTaskGroup(of: (Int, [Float]).self) { group in
            for (index, input) in inputs.enumerated() {
                group.addTask { (index, input.longBlock(by: .accelerate)) }
            }
            var transforms = [[Float]](repeating: [], count: inputs.count)
            for await (index, transform) in group {
                transforms[index] = transform
            }
            return transforms
        }

        // Assert
        for index in inputs.indices {
            let allowed = Self.tolerance(of: inputs[index].samples[...])
            #expect(
                Self.largestDifference(transforms[index][...], expected[index][...]) <= allowed,
                "encoder \(index)")
        }
    }

    /// How far the two implementations' transforms of `samples` may be
    /// apart at any number. Each rounds every number at each of its log2(N)
    /// stages to within ε, and no number there exceeds √2 Σ|s| (a window is
    /// at most 1, and |cos + sin| at most √2), so each is off by at most
    /// about log2(N) ε √2 Σ|s|, and the two by twice that: 28 ε Σ|s| for a
    /// long block. fft.c's sines and cosines, worked out from each other,
    /// are off the most: up to 10 ε Σ|s| from the exact transform, measured
    /// on a sine at each frequency of a long block; vDSP's, 0.4 ε Σ|s|.
    static func tolerance(of samples: ArraySlice<Float>) -> Float {
        let sum = samples.reduce(0) { $0 + Double(abs($1)) }
        let stages = log2(Double(samples.count))
        return Float(2 * stages * Double(Float.ulpOfOne) * 2.squareRoot() * sum)
    }

    /// The largest difference between two transforms' numbers at the same
    /// place, infinite where either isn't a number or they differ in length.
    static func largestDifference(_ some: ArraySlice<Float>, _ other: ArraySlice<Float>) -> Float {
        guard some.count == other.count else { return .infinity }
        return zip(some, other).reduce(0) { largest, pair in
            let difference = abs(pair.0 - pair.1)
            return difference.isNaN ? .infinity : max(largest, difference)
        }
    }
}

/// A signal at LAME's scale, where full scale is 32,768, long enough for a
/// long block and for the short blocks of a granule.
struct Signal: Sendable, CustomTestStringConvertible {
    let testDescription: String
    let samples: [Float]

    static let all: [Signal] = [
        Signal(testDescription: "silence", samples: wave { _ in 0 }),
        Signal(testDescription: "an impulse", samples: wave { $0 == 400 ? 30_000 : 0 }),
        Signal(
            testDescription: "a sine on one of a long block's frequencies",
            samples: wave { 20_000 * sin(2 * .pi * 37 * Double($0) / 1_024) }),
        Signal(
            testDescription: "A440 at 44.1 kHz, between them",
            samples: wave { 20_000 * sin(2 * .pi * 440 * Double($0) / 44_100) }),
        Signal(
            testDescription: "a full-scale square wave",
            samples: wave { $0 / 25 % 2 == 0 ? 32_767 : -32_768 }),
        Signal(testDescription: "quiet noise", samples: noise(seed: 9).samples.map { $0 / 1e7 }),
        noise(seed: 1), noise(seed: 2), noise(seed: 3),
    ]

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
struct Input: Sendable {
    /// LAME's left and right.
    static let channels: [Int32] = [0, 1]

    let samples: [Float]
    let channel: Int32
    private let left: [Float]
    private let right: [Float]

    init(_ signal: Signal, channel: Int32) {
        let other = Signal.noise(seed: 1_000).samples
        samples = signal.samples
        self.channel = channel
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

/// A deterministic random source, so a failure can be run again.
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
