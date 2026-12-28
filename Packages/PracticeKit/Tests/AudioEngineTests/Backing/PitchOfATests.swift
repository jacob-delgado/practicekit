@preconcurrency import AVFoundation
import AudioEngine
import Foundation
import Testing
import Tuner

/// The notes the app plays follow the pitch of A the person tunes to:
/// with the tuner at A = 442, a guitar tuned by it is in tune with a
/// lesson's note, a quiz's and the backing chords, which sounded at 440,
/// 7.9 cents away.
@MainActor
struct PitchOfATests {
    private static let rate = 48_000.0
    private static let pitchOfA = PitchOfA(hertz: 442)

    /// How far `samples`, heard a tenth of a second in, are from `note`
    /// at A = 442, in cents.
    private static func cents(
        from note: Int, in samples: [Float]
    ) throws -> Double {
        let start = Int(rate / 10)
        let heard = try #require(
            PitchDetector.pitch(of: Array(samples[start..<start + 4_096]), sampleRate: rate))
        return 1_200 * log2(heard.hertz / pitchOfA.hertz(ofMIDI: note))
    }

    /// An engine rendering offline, as a tone's would on a device.
    private static func offlineEngine() throws -> AVAudioEngine {
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_800)
        return engine
    }

    /// Half a second of what `engine` plays.
    private static func heard(from engine: AVAudioEngine) throws -> [Float] {
        let block = try #require(
            AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4_800))
        var samples: [Float] = []
        for _ in 0..<5 {
            _ = try engine.renderOffline(4_800, to: block)
            let left = try #require(block.floatChannelData?[0])
            samples += UnsafeBufferPointer(start: left, count: Int(block.frameLength))
        }
        return samples
    }

    @Test func aLessonOrQuizNoteSoundsAtThePitchOfA() throws {
        // Arrange: A4, as a lesson's fretboard note or a quiz's plays it
        let engine = try Self.offlineEngine()
        let tone = ReferenceTone(engine: engine)

        // Act
        tone.pluck(69, at: Self.pitchOfA)

        // Assert
        #expect(abs(try Self.cents(from: 69, in: Self.heard(from: engine))) <= 0.5)
    }

    @Test func aStrummedNoteSoundsAtThePitchOfA() throws {
        // Act: the A string, strummed alone, as a lesson's chord plays it
        let samples = ReferenceTone.strum([57], at: Self.pitchOfA, sampleRate: Self.rate)

        // Assert
        #expect(abs(try Self.cents(from: 57, in: samples)) <= 0.5)
    }

    @Test func aBackingChordSoundsAtThePitchOfA() throws {
        // Arrange: a chord of A4 alone over an A4 bass, for one bar
        let chord = ChordLoop.Chord(tonesMIDI: [69], bassMIDI: 69, bars: 1)

        // Act
        let samples = ChordLoop.samples(
            chords: [chord], tempoBPM: 60, sampleRate: Self.rate, pitchOfA: Self.pitchOfA)

        // Assert
        #expect(abs(try Self.cents(from: 69, in: samples)) <= 0.5)
    }
}
