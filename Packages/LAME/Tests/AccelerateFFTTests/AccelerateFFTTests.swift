import FFTComparison
import Foundation
import Testing

/// AccelerateFFT, which the app's LAME builds in place of fft.c: fft.c's
/// windows, bit for bit, and the transform fft.c computes, the unscaled
/// Hartley transform of the windowed samples. Each implementation is held
/// to the exact transform, fft.c too, so that the exact one is shown to be
/// fft.c's, and the two agree to within the sum of their bounds.
struct AccelerateFFTTests {
    @Test func theWindowsAreFFTcsBitForBit() {
        // Arrange
        let expected = Windows(by: .LAME)

        // Act
        let windows = Windows(by: .accelerate)

        // Assert
        #expect(windows.long.map(\.bitPattern) == expected.long.map(\.bitPattern))
        #expect(windows.shortHalf.map(\.bitPattern) == expected.shortHalf.map(\.bitPattern))
    }

    @Test(arguments: Implementation.both, Input.all)
    func theLongBlockIsHartleyTransformed(by implementation: Implementation, input: Input) {
        // Arrange
        let exact = HartleyTransform(of: input.samples[...], windowedBy: Windows(by: .LAME).long)

        // Act
        let transform = input.longBlock(by: implementation.kind)

        // Assert
        #expect(exact.largestError(of: transform[...]) <= implementation.allowedError)
    }

    @Test(arguments: Implementation.both, Input.all)
    func theShortBlocksAreHartleyTransformed(by implementation: Implementation, input: Input) {
        // Arrange: each block, from a third of a granule (192 samples) on
        let window = Windows(by: .LAME).short
        let length = fft_comparison_short_length
        let exact = (0..<fft_comparison_short_blocks).map { block in
            let start = 192 * (block + 1)
            return HartleyTransform(of: input.samples[start..<start + length], windowedBy: window)
        }

        // Act
        let transforms = input.shortBlocks(by: implementation.kind)

        // Assert
        for (block, exact) in exact.enumerated() {
            let numbers = block * length..<(block + 1) * length
            #expect(
                exact.largestError(of: transforms[numbers]) <= implementation.allowedError,
                "block \(block)")
        }
    }

    @Test func encodersTransformingAtOnceEachGetTheirOwnTransform() async {
        // Arrange: more encoders than threads can run at once
        let window = Windows(by: .LAME).long
        let inputs = (1...64).map { Input(.noise(seed: UInt64($0)), channel: 0) }
        let exact = inputs.map { HartleyTransform(of: $0.samples[...], windowedBy: window) }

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
            #expect(
                exact[index].largestError(of: transforms[index][...])
                    <= Implementation.accelerate.allowedError,
                "encoder \(index)")
        }
    }
}

/// One of fft.h's two implementations, and how far its transforms may be
/// from the exact ones, in units of ε Σ|x| (`HartleyTransform`). Both
/// bounds are empirical. They were measured on 2026-12-24, built at -O0
/// and at -O2 alike, against the exact transforms of an impulse at each of
/// a long block's 1,024 samples, of 5,858 pairs of impulses, of a sine at
/// each of its frequencies and of 200 noises, and of the short blocks of
/// each. The short blocks' worst were 4.6 (fft.c) and 4.2 (vDSP).
struct Implementation: Sendable, CustomTestStringConvertible {
    /// vDSP, whose worst was 5.0, for an impulse at sample 239: held to
    /// log2(1,024) √2 ≈ 14, the error of a long block's ten stages if each
    /// rounded to within ε numbers no larger than √2 Σ|x|.
    static let accelerate = Implementation(
        testDescription: "Accelerate", kind: .accelerate, allowedError: 14)

    /// fft.c works out each sine and cosine of a stage from the one before,
    /// up to 255 times, so its rounding builds up: its worst was 58.9, for
    /// an impulse at sample 319, and 22 for a sine. Held to 64, it still
    /// shows that the exact transform is fft.c's: a wrong sign, order or
    /// scale is some 10⁵ times further off. It holds for any build that
    /// keeps IEEE arithmetic: 58.9 is with multiply-adds fused, clang's
    /// default here, and 55 with them apart (`-ffp-contract=off`, as an
    /// x86_64 without FMA computes). `-ffast-math`, which nothing here
    /// passes, breaks it: about 66.
    static let fftc = Implementation(testDescription: "fft.c", kind: .LAME, allowedError: 64)

    static let both = [fftc, accelerate]

    let testDescription: String
    let kind: FFTImplementation
    let allowedError: Double
}

/// The exact Hartley transform of a block, in Double, unscaled and in
/// natural order, as fft.c computes it: H[k] = Σ x[n] (cos θ + sin θ), with
/// θ = 2πnk/N and x[n] = w[n] s[n], the sample under the window, each
/// product exact in Double. Its own rounding comes to a millionth of
/// ε Σ|x| at most.
struct HartleyTransform {
    let numbers: [Double]

    /// Σ|x|. No number of the transform exceeds √2 times it, and an
    /// implementation's rounding errors grow with it.
    let magnitude: Double

    init(of samples: ArraySlice<Float>, windowedBy window: [Float]) {
        let windowed = zip(window, samples).map { Double($0) * Double($1) }
        var numbers = [Double](repeating: .nan, count: windowed.count)
        // In C: a direct sum of N² terms takes a debug build's Swift seconds.
        fft_comparison_exact_hartley(windowed, Int32(windowed.count), &numbers)
        self.numbers = numbers
        magnitude = windowed.reduce(0) { $0 + abs($1) }
    }

    /// How far `transform` is from this one at its furthest, in units of
    /// ε Σ|x|, ε being Float's: infinite where it holds something that
    /// isn't a number or has another length, and anything but nothing for
    /// a transform of silence.
    func largestError(of transform: ArraySlice<Float>) -> Double {
        guard transform.count == numbers.count else { return .infinity }
        let largest = zip(transform, numbers).reduce(0.0) { largest, pair in
            let difference = abs(Double(pair.0) - pair.1)
            return difference.isNaN ? .infinity : max(largest, difference)
        }
        return largest == 0 ? 0 : largest / (Double(Float.ulpOfOne) * magnitude)
    }
}
