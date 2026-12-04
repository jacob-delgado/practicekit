import AudioEngine
import Foundation
import Testing

struct BandFocusTests {
    private static let sampleRate = 44_100.0

    /// The level, in decibels, of a `hertz` sine after `band`'s focus,
    /// measured once the filter and its fade have settled.
    private func level(ofTone hertz: Double, through band: FocusBand?) -> Double {
        var focus = BandFocus(sampleRate: Self.sampleRate)
        let block = 512
        var left = [Float](repeating: 0, count: block)
        var right = [Float](repeating: 0, count: block)
        var sum = 0.0
        var counted = 0
        for index in 0..<200 {
            for frame in 0..<block {
                let time = Double(index * block + frame) / Self.sampleRate
                left[frame] = Float(sin(2 * .pi * hertz * time))
                right[frame] = left[frame]
            }
            left.withUnsafeMutableBufferPointer { leftOut in
                right.withUnsafeMutableBufferPointer { rightOut in
                    focus.process(
                        StereoDestination(left: leftOut, right: rightOut), frames: block, band: band
                    )
                }
            }
            if index >= 100 {
                sum += left.reduce(0) { $0 + Double($1 * $1) }
                counted += block
            }
        }
        // A full-scale sine's mean square is a half.
        return 10 * log10(sum / Double(counted) / 0.5)
    }

    @Test(arguments: FocusBand.allCases)
    func keepsTheMiddleOfItsBand(_ band: FocusBand) {
        // Arrange
        let middle = sqrt(band.range.lowerBound * band.range.upperBound)

        // Act
        let decibels = level(ofTone: middle, through: band)

        // Assert
        #expect(abs(decibels) < 1)
    }

    @Test(arguments: FocusBand.allCases)
    func cutsWhatIsTwoOctavesOutside(_ band: FocusBand) {
        // Arrange
        let below = band.range.lowerBound / 4
        let above = min(band.range.upperBound * 4, 20_000)

        // Act
        let low = level(ofTone: below, through: band)
        let high = level(ofTone: above, through: band)

        // Assert
        #expect(low < -20)
        #expect(band == .highs || high < -20)
    }

    @Test func turningOnFadesInsteadOfJumping() {
        // Arrange: a low tone, which the highs' focus takes away entirely.
        var focus = BandFocus(sampleRate: Self.sampleRate)
        let block = 512
        var left = [Float](repeating: 0, count: block)
        var right = [Float](repeating: 0, count: block)
        var previous: Float = 0
        var biggestStep: Float = 0

        // Act: off for ten blocks, then on.
        for index in 0..<20 {
            for frame in 0..<block {
                let time = Double(index * block + frame) / Self.sampleRate
                left[frame] = Float(0.5 * sin(2 * .pi * 100 * time))
                right[frame] = left[frame]
            }
            left.withUnsafeMutableBufferPointer { leftOut in
                right.withUnsafeMutableBufferPointer { rightOut in
                    focus.process(
                        StereoDestination(left: leftOut, right: rightOut), frames: block,
                        band: index < 10 ? nil : .highs)
                }
            }
            for sample in left {
                biggestStep = max(biggestStep, abs(sample - previous))
                previous = sample
            }
        }

        // Assert: no step bigger than the tone's own, about 0.007 a frame.
        #expect(biggestStep < 0.01)
    }

    @Test func offLetsEverythingThrough() {
        // Arrange
        let hertz = 60.0

        // Act
        let decibels = level(ofTone: hertz, through: nil)

        // Assert
        #expect(abs(decibels) < 0.01)
    }
}
