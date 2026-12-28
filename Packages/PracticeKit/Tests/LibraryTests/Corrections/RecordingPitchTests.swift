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

    /// A case of the plain words: the recording's offset and the
    /// tuner's A, each in cents from A = 440 Hz, whether Match Your Tuner
    /// is on, and what is said.
    struct Plainly: Sendable, CustomTestStringConvertible {
        let offset: Int
        let tuner: Int
        let matches: Bool
        let said: String
        var testDescription: String {
            "\(offset) cents, tuner \(tuner), Match Your Tuner \(matches ? "on" : "off")"
        }
    }

    private static let matching = "; Match Your Tuner tunes it to your tuner as it plays"
    private static let notMatching = "; turn on Match Your Tuner to tune it to your tuner"

    /// Import says it in plain words, as its found pitch is for someone
    /// new to tuning: how it sits from the person's tuner, a little under
    /// 20 cents, and what the player does, as Match Your Tuner is on or
    /// off.
    @Test(arguments: [
        Plainly(offset: 2, tuner: 0, matches: true, said: "in tune with your tuner"),
        Plainly(offset: -18, tuner: 0, matches: true, said: "a little flat" + matching),
        Plainly(offset: 19, tuner: 0, matches: true, said: "a little sharp" + matching),
        Plainly(offset: -20, tuner: 0, matches: true, said: "flat" + matching),
        Plainly(offset: 40, tuner: 0, matches: true, said: "sharp" + matching),
        Plainly(offset: -18, tuner: 0, matches: false, said: "a little flat" + notMatching),
        Plainly(offset: 40, tuner: 0, matches: false, said: "sharp" + notMatching),
        // In tune with A = 440 Hz, a little flat of a tuner at 442
        Plainly(offset: 0, tuner: 8, matches: true, said: "a little flat" + matching),
        // 8 cents sharp of 440, in tune with a tuner at 442
        Plainly(offset: 8, tuner: 8, matches: false, said: "in tune with your tuner"),
    ])
    func itIsSaidPlainly(_ given: Plainly) {
        // Arrange
        let pitch = RecordingPitch(offset: Semitones(Double(given.offset) / 100))

        // Act
        let words = pitch.saidPlainly(
            tunerAt: Semitones(Double(given.tuner) / 100), matchesTuner: given.matches)

        // Assert
        #expect(words == given.said)
    }

    /// With the tuner at another A than 440 Hz, how far it is from that A
    /// follows, as the plain words go from it; at 440, nothing follows.
    @Test(arguments: [
        (0, 8, 442, "in tune with A = 440 Hz: 8 cents flat of your tuner's A = 442 Hz"),
        (8, 8, 442, "8 cents sharp of A = 440 Hz: in tune with your tuner's A = 442 Hz"),
        (-18, 0, 440, "18 cents flat of A = 440 Hz"),
    ])
    func itsFiguresFollowTheTuner(offset: Int, tuner: Int, hertz: Int, said: String) {
        // Arrange
        let pitch = RecordingPitch(offset: Semitones(Double(offset) / 100))

        // Act
        let words = pitch.said(tunerAt: Semitones(Double(tuner) / 100), hertz: hertz)

        // Assert
        #expect(words == Self.heldTogether(said))
    }

    /// `words` with each "A = 440 Hz" in them held together on a line, as
    /// the app says it.
    private static func heldTogether(_ words: String) -> String {
        words.replacing(" = ", with: "\u{00A0}=\u{00A0}").replacing(" Hz", with: "\u{00A0}Hz")
    }

    /// While a song imports, how it sits is said alone: what the player
    /// does about it waits for the song's own settings.
    @Test func howItSitsIsSaidAlone() {
        // Arrange
        let pitch = RecordingPitch(offset: Semitones(-0.18))

        // Act
        let words = pitch.howItSits(fromTunerAt: Semitones(0))

        // Assert
        #expect(words == "a little flat")
    }
}
