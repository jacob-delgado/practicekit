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

    /// A pluck ends as a hand mutes the string, over its last 50 ms, and is
    /// the same as a longer pluck until then: cut while it rang, a low E
    /// stepped from about 0.009 to silence at the end of every reference,
    /// lesson and scale note, a click.
    @Test(arguments: [40, 64])
    func aPluckEndsDampedNotCut(note: Int) {
        // Arrange: two seconds, and the same pluck a second longer
        let rate = 48_000.0
        let hertz = PitchOfA.standard.hertz(ofMIDI: note)
        let frames = Int(rate * 2)
        let damping = Int(rate / 20)

        // Act
        let samples = PluckedString.samples(
            hertz: hertz, sampleRate: rate, frames: frames, seed: note)
        let longer = PluckedString.samples(
            hertz: hertz, sampleRate: rate, frames: frames + Int(rate), seed: note)

        // Assert: rings as the longer one, then dies away to silence
        #expect(samples[..<(frames - damping)] == longer[..<(frames - damping)])
        let ringing = Self.rms(samples[(frames - damping - 240)..<(frames - damping)])
        let lastMillisecond = Self.rms(samples[(frames - 48)...])
        #expect(lastMillisecond < ringing / 100, "\(lastMillisecond) against \(ringing)")
        #expect(abs(samples[frames - 1]) < 1e-5)
    }

    /// A pluck shorter than 100 ms is damped over its last half, so it
    /// ends silent too, down to two samples. One sample is too short to
    /// damp, and no caller makes one.
    @Test(arguments: [2_400, 100, 2])
    func aShortPluckEndsSilentToo(frames: Int) throws {
        // Act
        let samples = PluckedString.samples(
            hertz: 110, sampleRate: 48_000, frames: frames, seed: frames)

        // Assert
        let last = try #require(samples.last)
        #expect(samples.count == frames)
        #expect(abs(last) < 1e-6, "\(last)")
    }

    private static func rms(_ samples: ArraySlice<Float>) -> Float {
        (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot()
    }
}
