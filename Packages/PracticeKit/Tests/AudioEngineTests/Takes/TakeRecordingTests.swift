import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

@MainActor
struct TakeRecordingTests {
    /// `seconds` of a 440 Hz string ringing at 0.5, at 44.1 kHz.
    private static func ringing(seconds: Double) -> [Float] {
        (0..<Int(seconds * 44_100)).map {
            Float(0.5 * sin(2 * Double.pi * 440 * Double($0) / 44_100))
        }
    }

    @Test func aTakeAt48kHzBecomesTheSongsRateWithItsPitchKept() {
        // Arrange: one second of A440 from an interface at 48 kHz
        let tone = (0..<48_000).map { Float(sin(2 * Double.pi * 440 * Double($0) / 48_000)) }

        // Act
        let converted = Take.resampled(tone, from: 48_000, to: 44_100)

        // Assert: a second at 44.1 kHz, still 440 rises a second
        let rises = zip(converted, converted.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
        #expect(abs(converted.count - 44_100) <= 64)
        #expect(abs(rises - 440) <= 2)
    }

    @Test func aTakeAtTheSongsRateIsUnchanged() {
        // Act
        let same = Take.resampled([0.1, 0.2, 0.3], from: 44_100, to: 44_100)

        // Assert
        #expect(same == [0.1, 0.2, 0.3])
    }

    @Test(arguments: [1.0, 0.5])
    func aTakeBegunBeforeTheSongKeepsWhatAnswersTheSong(speed: Double) {
        // Arrange: a second of playing, its first quarter second before the
        // song, as a take recorded from a count-in's first click is
        let samples = (0..<44_100).map(Float.init)
        let early = 11_024

        // Act
        let take = Take(samples: samples, sourceStart: -Int(Double(early) * speed), speed: speed)

        // Assert: it starts with the song, on the sample that answers it
        #expect(take.sourceStart == 0)
        #expect(take.samples.first == Float(early))
        #expect(take.samples.count == samples.count - early)
    }

    /// From the top, the count-in before the song is left out at the
    /// song's first frame, where the guitar may still ring: the take
    /// fades in from silence there, so it doesn't start with a click.
    @Test func aTakeBegunBeforeTheSongFadesInWhereItIsCut() {
        // Arrange: a string ringing at 0.5, cut near its peak
        let ringing = Self.ringing(seconds: 1)

        // Act
        let take = Take(samples: ringing, sourceStart: -11_050, speed: 1, fadingInOver: 441)

        // Assert: from silence, as played once the fade is done
        #expect(take.sourceStart == 0)
        #expect(take.samples.first == 0)
        #expect(Array(take.samples[441...]) == Array(ringing[(11_050 + 441)...]))
    }

    /// Counted in from the loop's start, ten seconds in: the take is
    /// placed from the count-in's first click, four seconds before, and
    /// what the input heard before the frame it is kept from answers none
    /// of the song.
    @Test(arguments: [1.0, 0.5])
    func aTakeCountedInMidwayKeepsWhatAnswersTheSongFromWhereItIsKept(speed: Double) {
        // Arrange: a second of playing, its first quarter second before
        // song frame 441,000
        let samples = (0..<44_100).map(Float.init)
        let early = 11_024
        let keptFrom = 441_000
        let recorded = Take(
            samples: samples, sourceStart: keptFrom - Int(Double(early) * speed), speed: speed)

        // Act
        let take = recorded.starting(at: keptFrom, fadingInOver: 0)

        // Assert: it starts there, on the sample that answers it
        #expect(take.sourceStart == keptFrom)
        #expect(take.samples.first == Float(early))
        #expect(take.samples.count == samples.count - early)
        #expect(take.id == recorded.id)
    }

    /// Cut where the guitar still rings, a take would start mid-waveform,
    /// with a click: it fades in from silence over the frames asked, 10 ms
    /// of the song's, and is as played from there.
    @Test(arguments: [1.0, 0.5])
    func aTakeCutWhereTheGuitarRingsFadesIn(speed: Double) {
        // Arrange: a string ringing at 0.5, cut near its peak
        let ringing = Self.ringing(seconds: 1)
        let early = 11_050
        let recorded = Take(
            samples: ringing, sourceStart: 441_000 - Int(Double(early) * speed), speed: speed)

        // Act
        let take = recorded.starting(at: 441_000, fadingInOver: 441)

        // Assert: from silence, each sample of the fade as far up as it
        // has come, then as played
        let played = Array(ringing.dropFirst(early))
        let faded = (0..<441).map { played[$0] * Float($0) / 441 }
        #expect(take.samples.count == played.count)
        #expect(take.samples.first == 0)
        #expect(zip(take.samples[..<441], faded).allSatisfy { abs($0 - $1) < 1e-6 })
        #expect(Array(take.samples[441...]) == Array(played[441...]))
    }

    @Test func aTakeBegunAfterTheSongCameInKeepsAllOfIt() {
        // Arrange: Record pressed as the count-in ended, its first sample
        // after the song came in
        let recorded = Take(samples: [0.1, 0.2, 0.3], sourceStart: 441_100, speed: 1)

        // Act
        let take = recorded.starting(at: 441_000, fadingInOver: 441)

        // Assert
        #expect(take.sourceStart == 441_100)
        #expect(take.samples == [0.1, 0.2, 0.3])
    }

    @Test func aRecordingStartsWhereTheSongIs() throws {
        // Arrange: offline, a second into the song
        let rate = 44_100.0
        let silence = [Float](repeating: 0, count: Int(rate * 4))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        let player = try PracticePlayer(stems: stems, output: .offline)
        player.play()
        _ = try player.renderOffline(frames: 44_100)

        // Act: record a second of playing
        try player.startRecording(channel: .first)
        let recording = player.isRecording
        _ = try player.renderOffline(frames: 44_100)
        let take = try #require(player.stopRecording()).take()

        // Assert
        #expect(recording)
        #expect(!player.isRecording)
        #expect(abs(take.sourceStart - 44_100) <= 4_096)
        #expect(abs(take.samples.count - 44_100) <= 4_096)
        #expect(take.speed == 1)
    }

    /// A take keeps the pitch the song played at as it began, Key and
    /// tuning correction apart: one played along a Key away would be out
    /// of tune with the song.
    @Test func aTakeKeepsThePitchItBeganAt() throws {
        // Arrange: offline, the song up 2, pulled 17 cents toward the tuner
        let silence = [Float](repeating: 0, count: 44_100 * 2)
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: 44_100)
        }
        let player = try PracticePlayer(stems: stems, output: .offline)
        let pitch = PlayedPitch(keyShift: .up(2), tuningCorrectionSemitones: 0.17)
        player.pitch = pitch
        player.play()

        // Act: recorded for a second, the Key moved meanwhile
        try player.startRecording(channel: 0)
        player.pitch = .asRecorded
        _ = try player.renderOffline(frames: 44_100)
        let take = try #require(player.stopRecording()).take()

        // Assert
        #expect(take.pitch == pitch)
    }

    /// Record where Play first jumps, as at the song's end: the input
    /// starts, then Play jumps the song back. The take is placed where the
    /// song plays from after the jump, as on a device the first block
    /// played since it began places it, never where the song stood.
    @Test func aTakeBegunAsPlayJumpsStartsWhereTheSongPlaysFrom() throws {
        // Arrange: offline, paused three seconds into the song
        let rate = 44_100.0
        let silence = [Float](repeating: 0, count: Int(rate * 4))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        let player = try PracticePlayer(stems: stems, output: .offline)
        player.seek(toSeconds: 3)
        _ = try player.renderOffline(frames: 512)

        // Act: Record, which plays from the top, a second
        try player.startRecording(channel: .first)
        player.play(fromFrame: 0)
        _ = try player.renderOffline(frames: 44_100)
        let recording = player.stopRecording()

        // Assert: kept, from the top
        let take = try #require(recording).take()
        #expect(take.sourceStart == 0)
        #expect(abs(take.samples.count - 44_100) <= 4_096)
    }

    @Test(arguments: [1.0, 0.5])
    func aTakeEndingAtAFrameKeepsWhatAnswersTheSongBeforeIt(speed: Double) {
        // Arrange: a second of playing from song frame 1,000, as a take
        // the loop moved on from has, half of it before the loop's end
        let recorded = Take(
            samples: (0..<44_100).map(Float.init), sourceStart: 1_000, speed: speed)
        let loopEnd = 1_000 + Int(22_050 * speed)

        // Act
        let take = recorded.ending(at: loopEnd, fadingOutOver: 0)

        // Assert: what answers the song up to the loop's end, and no more
        #expect(take.sourceRange == 1_000..<loopEnd)
        #expect(take.samples.count == 22_050)
        #expect(take.samples.last == 22_049)
        #expect(take.id == recorded.id)
    }

    /// Ended at the loop's end where the guitar rings on, a take would
    /// stop mid-waveform, with a click: it fades out to silence over the
    /// frames asked.
    @Test func aTakeEndedWhereTheGuitarRingsFadesOut() {
        // Arrange: a string ringing at 0.5, ended at its peak
        let ringing = Self.ringing(seconds: 1)
        let recorded = Take(samples: ringing, sourceStart: 0, speed: 1)

        // Act
        let take = recorded.ending(at: 22_075, fadingOutOver: 441)

        // Assert: as played, then falling to silence at its end
        #expect(take.samples.count == 22_075)
        #expect(Array(take.samples[..<21_634]) == Array(ringing[..<21_634]))
        #expect(take.samples.last == 0)
        #expect(abs(take.samples[21_854]) < abs(ringing[21_854]))
    }

    @Test func aTakeTheLoopMovedOnFromEndsAtTheLoopsEnd() throws {
        // Arrange: offline, a second's loop, a quarter of a second in
        let rate = 44_100.0
        let silence = [Float](repeating: 0, count: Int(rate * 4))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        let player = try PracticePlayer(stems: stems, output: .offline)
        player.loop = 0..<44_100
        player.play()
        _ = try player.renderOffline(frames: 11_025)
        try player.startRecording(channel: .first)
        _ = try player.renderOffline(frames: 44_100)
        try #require(player.completedLoopPasses == 1)

        // Act: stopped as the loop moved on from the take's pass
        let take = try #require(player.stopRecordingAtTheLoopsEnd()).take()

        // Assert: from where it began to the loop's end
        #expect(abs(take.sourceStart - 11_025) <= 4_096)
        #expect(take.sourceRange.upperBound == 44_100)
        #expect(!player.isRecording)
    }
}
