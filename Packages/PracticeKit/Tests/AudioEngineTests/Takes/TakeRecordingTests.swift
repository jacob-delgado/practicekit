import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

@MainActor
struct TakeRecordingTests {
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

    /// Counted in from the loop's start, ten seconds in: the take is
    /// placed from the count-in's first click, four seconds before, and
    /// what the input heard then answers none of the song.
    @Test(arguments: [1.0, 0.5])
    func aTakeCountedInMidwayKeepsWhatAnswersTheSongFromWhereItCameIn(speed: Double) {
        // Arrange: a second of playing, its first quarter second in the
        // count-in to song frame 441,000
        let samples = (0..<44_100).map(Float.init)
        let early = 11_024
        let countedInTo = 441_000
        let recorded = Take(
            samples: samples, sourceStart: countedInTo - Int(Double(early) * speed), speed: speed)

        // Act
        let take = recorded.starting(at: countedInTo)

        // Assert: it starts where the song came in, on the sample that
        // answers it
        #expect(take.sourceStart == countedInTo)
        #expect(take.samples.first == Float(early))
        #expect(take.samples.count == samples.count - early)
        #expect(take.id == recorded.id)
    }

    @Test func aTakeBegunAfterTheSongCameInKeepsAllOfIt() {
        // Arrange: Record pressed as the count-in ended, its first sample
        // after the song came in
        let recorded = Take(samples: [0.1, 0.2, 0.3], sourceStart: 441_100, speed: 1)

        // Act
        let take = recorded.starting(at: 441_000)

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
        try player.startRecording(channel: 0)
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

    @Test(arguments: [1.0, 0.5])
    func aTakeEndingAtAFrameKeepsWhatAnswersTheSongBeforeIt(speed: Double) {
        // Arrange: a second of playing from song frame 1,000, as a take
        // the loop moved on from has, half of it before the loop's end
        let recorded = Take(
            samples: (0..<44_100).map(Float.init), sourceStart: 1_000, speed: speed)
        let loopEnd = 1_000 + Int(22_050 * speed)

        // Act
        let take = recorded.ending(at: loopEnd)

        // Assert: what answers the song up to the loop's end, and no more
        #expect(take.sourceRange == 1_000..<loopEnd)
        #expect(take.samples.count == 22_050)
        #expect(take.samples.last == 22_049)
        #expect(take.id == recorded.id)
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
        try player.startRecording(channel: 0)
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
