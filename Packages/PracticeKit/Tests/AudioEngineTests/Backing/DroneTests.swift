import AudioEngine
import Foundation
import Testing

struct DroneTests {
    /// The strength of `hertz` in `samples` (the Goertzel algorithm).
    private func strength(of hertz: Double, in samples: [Float], rate: Double) -> Double {
        let coefficient = 2 * cos(2 * Double.pi * hertz / rate)
        var (previous, beforeThat) = (0.0, 0.0)
        for sample in samples {
            let current = Double(sample) + coefficient * previous - beforeThat
            beforeThat = previous
            previous = current
        }
        return previous * previous + beforeThat * beforeThat - coefficient * previous * beforeThat
    }

    @Test func aDroneSoundsItsRootNotTheNoteNextToIt() {
        // Arrange: A, 110 Hz
        let rate = 48_000.0

        // Act
        let samples = Drone.samples(rootHertz: 110, sampleRate: rate, seconds: 2)

        // Assert: far stronger at A than at B flat
        let root = strength(of: 110, in: samples, rate: rate)
        let neighbor = strength(of: 110 * pow(2, 1.0 / 12), in: samples, rate: rate)
        #expect(root > neighbor * 100)
    }

    @Test func aDroneLoopsWithoutAClick() {
        // Act
        let samples = Drone.samples(rootHertz: 98, sampleRate: 48_000, seconds: 2)

        // Assert: from the last sample back to the first is a step like any
        // other, not a jump
        let steps = zip(samples, samples.dropFirst()).map { abs($1 - $0) }
        let wrap = abs(samples[0] - samples[samples.count - 1])
        #expect(samples.count == 96_000)
        #expect(wrap <= (steps.max() ?? 0) * 1.01)
    }

    @Test func aDroneStaysWellUnderFullScale() {
        // Act
        let samples = Drone.samples(rootHertz: 65.4, sampleRate: 48_000, seconds: 1)

        // Assert: room for the guitar on top
        #expect(samples.allSatisfy { abs($0) <= 0.5 + 1e-6 })
        #expect(samples.contains { abs($0) > 0.3 })
    }
}
