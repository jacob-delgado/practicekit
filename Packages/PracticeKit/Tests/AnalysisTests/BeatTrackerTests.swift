import Analysis
import Audio
import Foundation
import Testing

struct BeatTrackerTests {
    private static let rate = 22_050.0

    /// Short clicks at `times` seconds in `seconds` of audio.
    private static func clicks(at times: [Double], seconds: Double) -> AudioSamples {
        var samples = [Float](repeating: 0, count: Int(seconds * rate))
        for time in times {
            let start = Int(time * rate)
            for index in 0..<220 where start + index < samples.count {
                samples[start + index] =
                    Float(sin(2 * .pi * 1_500 * Double(index) / rate) * exp(-Double(index) / 40))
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
