import Audio
import AudioEngine
import Foundation
import Library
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
}
