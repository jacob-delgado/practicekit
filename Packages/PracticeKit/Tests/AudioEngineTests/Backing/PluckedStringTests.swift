import AudioEngine
import Foundation
import Testing
import Tuner

/// A plucked string sounds its note, as the tuner hears it: the loop of a
/// fraction of a sample too short made every note sharp, the B string's
/// by 8 cents at 48 kHz and a 12th-fret E's by 10 at 44.1 kHz.
struct PluckedStringTests {
    /// Every open string of standard tuning and each fret up to the 15th,
    /// as MIDI notes, low E to the high E's 15th fret.
    private static let notes = Array(
        Set([40, 45, 50, 55, 59, 64].flatMap { open in (0...15).map { open + $0 } })
    )
    .sorted()

    @Test(arguments: [44_100.0, 48_000.0], notes)
    func aPluckedNoteSoundsWithinHalfACent(sampleRate: Double, note: Int) throws {
        // Arrange
        let hertz = PitchOfA.standard.hertz(ofMIDI: note)

        // Act: half a second plucked, heard a tenth of a second in
        let samples = PluckedString.samples(
            hertz: hertz, sampleRate: sampleRate, frames: Int(sampleRate / 2), seed: note)
        let start = Int(sampleRate / 10)
        let heard = try #require(
            PitchDetector.pitch(of: Array(samples[start..<start + 4_096]), sampleRate: sampleRate))

        // Assert
        let cents = 1_200 * log2(heard.hertz / hertz)
        #expect(abs(cents) <= 0.5, "\(cents) cents")
    }
}
