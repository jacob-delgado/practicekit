import Analysis
import Audio
import Foundation
import Testing

struct BeatTrackerTests {
    private static let rate = 22_050.0

    /// Short clicks at `times` seconds in `seconds` of audio, each as loud
    /// as `loudness` says for its number: all full by default.
    private static func clicks(
        at times: [Double], seconds: Double, loudness: (Int) -> Double = { _ in 1 }
    ) -> AudioSamples {
        var samples = [Float](repeating: 0, count: Int(seconds * rate))
        for (number, time) in times.enumerated() {
            let start = Int(time * rate)
            for index in 0..<220 where start + index < samples.count {
                samples[start + index] = Float(
                    loudness(number) * sin(2 * .pi * 1_500 * Double(index) / rate)
                        * exp(-Double(index) / 40))
            }
        }
        return AudioSamples(channels: [samples], sampleRate: rate)
    }

    @Test func aSteadyClickIsFoundOnItsBeats() throws {
        // Arrange: 120 BPM, the first click a quarter second in
        let times = (0..<40).map { 0.25 + Double($0) * 0.5 }

        // Act
        let grid = try #require(BeatTracker.track(Self.clicks(at: times, seconds: 20.5)))

        // Assert: every beat found within 25 ms of a click, nearly all found
        let matched = grid.beats.filter { beat in times.contains { abs($0 - beat) < 0.025 } }
        #expect(matched.count >= 36)
        #expect(abs((grid.tempoBPM ?? 0) - 120) < 2)
    }

    @Test func eachBeatFoundSaysHowStrongItIs() throws {
        // Arrange: 120 BPM, every fourth click loud and the rest soft
        let times = (0..<40).map { 0.25 + Double($0) * 0.5 }
        let audio = Self.clicks(at: times, seconds: 20.5) { $0.isMultiple(of: 4) ? 1 : 0.2 }

        // Act
        let grid = try #require(BeatTracker.track(audio))

        // Assert: a strength for each beat, the loud clicks' stronger on
        // average (how a click lands on the analysis frames varies each one)
        #expect(grid.strengths.count == grid.beats.count)
        let loud = stride(from: 0, to: times.count, by: 4).map { times[$0] }
        let isLoud = grid.beats.map { beat in loud.contains { abs($0 - beat) < 0.025 } }
        let loudOnes = zip(grid.strengths, isLoud).filter(\.1).map(\.0)
        let softOnes = zip(grid.strengths, isLoud).filter { !$0.1 }.map(\.0)
        #expect(loudOnes.count >= 9 && softOnes.count >= 27)
        #expect(Self.mean(loudOnes) > Self.mean(softOnes) * 1.2)
    }

    private static func mean(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }

    @Test func aBandThatSpeedsUpIsFollowed() throws {
        // Arrange: from 110 BPM to about 130 over 40 beats
        var times: [Double] = [0.3]
        for index in 1..<40 {
            let bpm = 110 + 20 * Double(index) / 40
            times.append(times[index - 1] + 60 / bpm)
        }

        // Act
        let grid = try #require(
            BeatTracker.track(Self.clicks(at: times, seconds: (times.last ?? 0) + 1)))

        // Assert: the late, faster clicks are found too
        let late = times.suffix(10)
        let found = late.filter { click in grid.beats.contains { abs($0 - click) < 0.03 } }
        #expect(found.count >= 8)
    }

    @Test func silenceHasNoBeats() {
        // Act & Assert
        let silence = AudioSamples(
            channels: [[Float](repeating: 0, count: 22_050 * 5)], sampleRate: Self.rate)
        #expect(BeatTracker.track(silence) == nil)
    }
}
