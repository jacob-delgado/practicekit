import Audio
import Library
import Testing

/// How far a recording sits from A = 440 Hz, judged as a tuner judges a
/// string: within 3 cents it is in tune and left alone, past them it is
/// moved, by the player to the person's tuner, by export to A = 440 Hz.
struct RecordingPitchTests {
    /// "A = 440 Hz", held together on a line.
    private static let a440 = "A\u{00A0}=\u{00A0}440\u{00A0}Hz"

    @Test(arguments: [(0.02, 0.0), (-0.029, 0.0), (0.07, -0.07), (-0.18, 0.18)])
    func itIsRetunedToA440OnlyPastWhatATunerCallsInTune(offset: Double, move: Double) {
        // Arrange
        let pitch = RecordingPitch(offset: Semitones(offset))

        // Act
        let correction = pitch.correctionToA440

        // Assert
        #expect(correction == Semitones(move))
    }

    @Test(arguments: [(0.0, 0.0785, 0.0785), (0.05, 0.06, 0.0)])
    func itIsMovedTowardTheTunersPitchOfA(offset: Double, tuner: Double, move: Double) {
        // Arrange
        let pitch = RecordingPitch(offset: Semitones(offset))

        // Act
        let correction = pitch.correction(toTunerAt: Semitones(tuner))

        // Assert
        #expect(correction == Semitones(move))
    }

    @Test(arguments: [
        (0.02, "in tune with \(a440)", "in tune"),
        (-0.18, "18 cents flat of \(a440)", "18 cents flat"),
        (0.23, "23 cents sharp of \(a440)", "23 cents sharp"),
    ])
    func itIsSaidAsATunerSaysIt(offset: Double, said: String, off: String) {
        // Arrange
        let pitch = RecordingPitch(offset: Semitones(offset))

        // Act
        let words = (pitch.said, pitch.off)

        // Assert
        #expect(words == (said, off))
    }
}
