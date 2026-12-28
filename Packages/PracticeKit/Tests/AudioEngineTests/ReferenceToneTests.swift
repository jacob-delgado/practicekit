import AudioEngine
import Testing
import Tuner

struct ReferenceToneTests {
    @Test func aStrumStartsEachStringALittleAfterTheLast() {
        // Arrange: three strings, 25 ms apart at 48 kHz
        let rate = 48_000.0

        // Act
        let samples = ReferenceTone.strum(
            [40, 45, 50], at: .standard, sampleRate: rate, seconds: 1)

        // Assert: a second of strings plus the stagger
        #expect(samples.count == 48_000 + 3 * 1_200)
        #expect(samples.prefix(1_200).contains { $0 != 0 })
    }

    @Test func aStrumNeverClips() {
        // Act: six strings at once
        let samples = ReferenceTone.strum(
            [40, 45, 50, 55, 59, 64], at: .standard, sampleRate: 48_000, spread: 0, seconds: 0.5)

        // Assert
        #expect(samples.allSatisfy { abs($0) <= 0.9 + 1e-6 })
    }

    @Test func nothingToStrumIsSilence() {
        // Act & Assert
        #expect(
            ReferenceTone.strum([], at: .standard, sampleRate: 48_000, seconds: 0.1).allSatisfy {
                $0 == 0
            })
    }
}
