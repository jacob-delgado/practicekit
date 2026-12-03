import AudioEngine
import Testing

struct ReferenceToneTests {
    @Test func aStrumStartsEachStringALittleAfterTheLast() {
        // Arrange: three strings, 25 ms apart at 48 kHz
        let rate = 48_000.0

        // Act
        let samples = ReferenceTone.strum(hertz: [82.4, 110, 146.8], sampleRate: rate, seconds: 1)

        // Assert: a second of strings plus the stagger
        #expect(samples.count == 48_000 + 3 * 1_200)
        #expect(samples.prefix(1_200).contains { $0 != 0 })
    }

    @Test func aStrumNeverClips() {
        // Act: six strings at once
        let samples = ReferenceTone.strum(
            hertz: [82.4, 110, 146.8, 196, 246.9, 329.6], sampleRate: 48_000, spread: 0,
            seconds: 0.5)

        // Assert
        #expect(samples.allSatisfy { abs($0) <= 0.9 + 1e-6 })
    }

    @Test func nothingToStrumIsSilence() {
        // Act & Assert
        #expect(
            ReferenceTone.strum(hertz: [], sampleRate: 48_000, seconds: 0.1).allSatisfy { $0 == 0 })
    }
}
