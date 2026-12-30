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

    /// A low E whose samples are known, as the tone would pluck it, so
    /// what is heard can be held against it sample for sample: a pluck's
    /// own noise is new each time.
    private static let lowE = PluckedString.samples(
        hertz: 82.41, sampleRate: 48_000, frames: 96_000, seed: 3)

    /// Learn plucks a melody's notes 380 ms apart: the next starts while
    /// the last still rings, and the last dies away under it, as a
    /// guitarist's does, rather than stopping dead, which clicked.
    @MainActor
    @Test func aNoteStartedWhileTheLastRingsLetsTheLastDieAway() throws {
        // Arrange: an engine rendering offline at 48 kHz, and a second
        // note whose samples are known too, to take away from what is heard
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_800)
        let tone = ReferenceTone(engine: engine)
        let second = PluckedString.samples(
            hertz: 440, sampleRate: 48_000, frames: 24_000, seed: 7)
        let start = 18_240

        // Act: the low E, then the second note 380 ms later
        tone.play(Self.lowE)
        var heard = try Self.render(start, of: engine, format: format)
        tone.play(second)
        heard += try Self.render(9_600, of: engine, format: format)

        // Assert: what is left once the second note is taken away is the
        // low E going on as it would have, dying away, with no step, and
        // gone 50 ms on
        let dying = (0..<9_600).map { heard[start + $0] - second[$0] }
        let undamped = Self.lowE[start..<(start + 240)]
        #expect(
            Self.loudness(dying[0..<240]) >= Self.loudness(undamped) * 0.97,
            "rings on as the next starts")
        #expect(
            Self.largestStep([heard[start - 1]] + dying[0..<240])
                <= Self.largestStep(Self.lowE[(start - 240)..<start]) * 2,
            "no step where the next starts")
        #expect(dying[2_400...].allSatisfy { $0 == 0 }, "gone 50 ms after the next starts")
    }

    /// Stopped, a note dies away over 50 ms, as it does under the next,
    /// rather than stopping dead, then is silent.
    @MainActor
    @Test func aStoppedNoteDiesAwayThenIsSilent() throws {
        // Arrange: the low E ringing a tenth of a second
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_800)
        let tone = ReferenceTone(engine: engine)
        tone.play(Self.lowE)
        let before = try Self.render(4_800, of: engine, format: format)

        // Act
        tone.stop()
        let after = try Self.render(4_800, of: engine, format: format)

        // Assert: going on as it would have as it stops, dying away with
        // no step, and silent from 50 ms
        #expect(
            Self.loudness(after[0..<240]) >= Self.loudness(Self.lowE[4_800..<5_040]) * 0.97,
            "dies away rather than stopping dead")
        #expect(
            Self.largestStep([before[4_799]] + after[0..<240])
                <= Self.largestStep(Self.lowE[4_560..<4_800]) * 2,
            "no step where it stops")
        #expect(after[2_400...].allSatisfy { $0 == 0 }, "silent 50 ms after the stop")
    }

    /// Notes struck faster than they die away, as a held key repeats:
    /// each new one starts as those before go on dying away from where
    /// they were, none cut off or started over, so nothing clicks.
    @MainActor
    @Test func notesStruckTenMillisecondsApartNeverStep() throws {
        // Arrange: sounds that swell in over 50 ms and then hold, so any
        // step heard is a voice's gain jumping, not a sound's own
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_800)
        let tone = ReferenceTone(engine: engine)
        let swell = (0..<48_000).map { Float(0.3 * min(Double($0) / 2_400, 1)) }

        // Act: three, 10 ms apart, and what follows them
        tone.play(swell)
        var heard = try Self.render(480, of: engine, format: format)
        tone.play(swell)
        heard += try Self.render(480, of: engine, format: format)
        tone.play(swell)
        heard += try Self.render(4_800, of: engine, format: format)

        // Assert: no step past what a swell and a 50 ms die-away make;
        // a dying voice started over stepped 0.012
        #expect(Self.loudness(heard[4_800...]) > 0.25, "the last swell heard, held at 0.3")
        #expect(Self.largestStep(heard) < 0.002, "no click as each starts")
    }

    /// Learn plucks a melody's notes 380 ms apart: the next starts while
    /// the last still rings, and the two together stay within full scale.
    @MainActor
    @Test func aMelodysNotesOverlappingStayWithinFullScale() throws {
        // Arrange: three strings plucked, their samples known
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_800)
        let tone = ReferenceTone(engine: engine)
        let notes = [110.0, 123.47, 130.81].enumerated().map { seed, hertz in
            PluckedString.samples(hertz: hertz, sampleRate: 48_000, frames: 96_000, seed: seed)
        }

        // Act
        var heard: [Float] = []
        for note in notes {
            tone.play(note)
            heard += try Self.render(18_240, of: engine, format: format)
        }

        // Assert: each note heard over the last as it dies away, then
        // alone, so the two were summed where they overlap
        for (index, start) in [18_240, 36_480].enumerated() {
            let next = notes[index + 1]
            let underIt = zip(heard[start..<(start + 2_400)], next).map { abs($0 - $1) }
            #expect(underIt.max() ?? 0 > 0.01, "the last note under the next")
            #expect(
                Array(heard[(start + 2_400)..<(start + 4_800)]) == Array(next[2_400..<4_800]),
                "the next alone once the last has died away")
        }
        #expect(heard.allSatisfy { abs($0) <= 1 }, "never past full scale")
    }

    /// A tone let go while it plays stops its engine first, so the
    /// render thread never reads on past the sounds kept for it.
    @MainActor
    @Test func aToneLetGoStopsItsEngine() throws {
        // Arrange: the low E playing on an engine the test keeps
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_800)
        var tone: ReferenceTone? = ReferenceTone(engine: engine)
        tone?.play(Self.lowE)
        try #require(engine.isRunning)

        // Act
        tone = nil

        // Assert
        #expect(!engine.isRunning, "stopped as the tone went")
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

    /// `frames` of what `engine` plays, rendered offline a block at a time.
    @MainActor
    private static func render(
        _ frames: Int, of engine: AVAudioEngine, format: AVAudioFormat
    ) throws -> [Float] {
        let block = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800))
        var samples: [Float] = []
        while samples.count < frames {
            let count = min(4_800, frames - samples.count)
            let status = try engine.renderOffline(AVAudioFrameCount(count), to: block)
            try #require(status == .success)
            let mono = try #require(block.floatChannelData?[0])
            samples += UnsafeBufferPointer(start: mono, count: Int(block.frameLength))
        }
        return samples
    }

    /// The root mean square of `samples`.
    private static func loudness(_ samples: some Collection<Float>) -> Float {
        (samples.map { $0 * $0 }.reduce(0, +) / Float(max(samples.count, 1))).squareRoot()
    }

    /// The largest change from one sample of `samples` to the next.
    private static func largestStep(_ samples: some Collection<Float>) -> Float {
        zip(samples, samples.dropFirst()).map { abs($1 - $0) }.max() ?? 0
    }
}
