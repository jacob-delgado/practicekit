@preconcurrency import AVFoundation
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

    /// The tuner's reference rings about four seconds, long enough to hear
    /// beside the string tuned to it, then is silent: it stopped at two.
    @MainActor
    @Test func theTunersReferenceRingsFourSeconds() throws {
        // Arrange: an engine rendering offline, at 48 kHz
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_800)
        let tone = ReferenceTone(engine: engine)

        // Act: the low E plucked, and four and a half seconds heard
        tone.pluck(40, at: .standard)
        let block = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800))
        var samples: [Float] = []
        for _ in 0..<45 {
            _ = try engine.renderOffline(4_800, to: block)
            let mono = try #require(block.floatChannelData?[0])
            samples += UnsafeBufferPointer(start: mono, count: Int(block.frameLength))
        }

        // Assert: still ringing at 3.5 seconds, silent from 4.1
        let late = samples[168_000..<172_800]
        #expect(late.map(abs).max() ?? 0 > 0.01, "rings at 3.5 seconds")
        #expect(samples[196_800...].allSatisfy { $0 == 0 }, "silent after four seconds")
    }

    /// The tuner hears its reference through the Mac's microphone for as
    /// long as it sounds, so it says when that ends.
    @MainActor
    @Test func aPluckSaysWhenItStopsSounding() throws {
        // Arrange
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_800)
        let tone = ReferenceTone(engine: engine)
        let before = ContinuousClock.now

        // Act
        tone.pluck(40, at: .standard)

        // Assert: four seconds on from the pluck, however long making its
        // sound took, as under the Thread Sanitizer
        let after = ContinuousClock.now
        let until = try #require(tone.soundsUntil, "sounding")
        #expect(until >= before + .seconds(4), "\(until - before) from the pluck's start")
        #expect(until <= after + .seconds(4.1), "\(until - after) from its end")
    }

    @MainActor
    @Test func aStoppedOrSilentToneSoundsNothing() throws {
        // Arrange
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_800)
        let stopped = ReferenceTone(engine: engine)
        let silent = ReferenceTone(engine: AVAudioEngine(), silent: true)
        stopped.pluck(40, at: .standard)

        // Act
        stopped.stop()
        silent.pluck(40, at: .standard)

        // Assert
        #expect(stopped.soundsUntil == nil, "stopped")
        #expect(silent.soundsUntil == nil, "silent")
    }
}
