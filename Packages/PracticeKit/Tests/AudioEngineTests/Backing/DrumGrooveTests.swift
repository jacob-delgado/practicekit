import AudioEngine
import Testing

struct DrumGrooveTests {
    /// The energy of `count` samples from `start` (wrapping round the bar).
    private func energy(_ samples: [Float], from start: Int, count: Int) -> Float {
        (0..<count).reduce(0) { sum, offset in
            let sample = samples[(start + offset + samples.count) % samples.count]
            return sum + sample * sample
        }
    }

    @Test func aGrooveIsExactlyOneBarSoItCannotDrift() {
        // Act: 4/4 at 120 BPM, 48 kHz: four half-second beats
        let bar = DrumGroove.samples(style: .rock, bpm: 120, sampleRate: 48_000)

        // Assert
        #expect(bar.count == 96_000)
    }

    @Test(arguments: DrumGroove.Style.allCases)
    func everyHitLandsOnItsStep(style: DrumGroove.Style) {
        // Arrange
        let rate = 48_000.0
        let bar = DrumGroove.samples(style: style, bpm: 100, sampleRate: rate)
        let window = Int(rate * 0.01)

        // Act
        let onsets = style.hits.map { hit in
            Int((Double(hit.step) * Double(bar.count) / Double(style.steps)).rounded())
        }

        // Assert: louder just after each hit than just before it
        for onset in onsets {
            let after = energy(bar, from: onset, count: window)
            #expect(after > energy(bar, from: onset - window, count: window))
        }
    }

    @Test(arguments: DrumGroove.Style.allCases)
    func aGrooveNeverClips(style: DrumGroove.Style) {
        // Act
        let bar = DrumGroove.samples(style: style, bpm: 180, sampleRate: 48_000)

        // Assert
        #expect(bar.allSatisfy { abs($0) <= 0.9 + 1e-6 })
    }

    @Test func theSameGrooveIsTheSameEveryTime() {
        // Act
        let first = DrumGroove.samples(style: .shuffle, bpm: 90, sampleRate: 44_100)
        let second = DrumGroove.samples(style: .shuffle, bpm: 90, sampleRate: 44_100)

        // Assert: the noise is seeded, so tests and listening are repeatable
        #expect(first == second)
    }
}
