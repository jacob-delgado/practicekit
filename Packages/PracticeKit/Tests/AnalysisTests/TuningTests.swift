import Analysis
import Library
import Testing

struct TuningTests {
    @Test(arguments: [0.0, 30.0, -20.0, 45.0])
    func findsHowFarAChordSitsFromA440(cents: Double) throws {
        // Arrange
        let chord = MusicSignals.chord(cents: cents)

        // Act
        let offset = try #require(Tuning.offset(of: chord))

        // Assert: within 2 cents
        #expect(abs(offset.value * 100 - cents) <= 2)
    }

    @Test func silenceHasNoTuning() {
        // Arrange
        let silence = Signals.silence(seconds: 2)

        // Act
        let offset = Tuning.offset(of: silence)

        // Assert
        #expect(offset == nil)
    }
}
