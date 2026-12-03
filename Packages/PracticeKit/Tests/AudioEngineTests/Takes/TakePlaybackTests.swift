import Audio
import AudioEngine
import Foundation
import Library
import Testing

struct TakePlaybackTests {
    private static let rate = 44_100.0
    private static let block = 512

    /// A renderer over `seconds` of silent stems.
    private static func renderer(seconds: Double) throws -> PracticeRenderer {
        let silence = [Float](repeating: 0, count: Int(seconds * rate))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        return try PracticeRenderer(stems: stems)
    }

    /// The left channel over `blocks` blocks under `control`.
    private static func render(
        _ renderer: PracticeRenderer, _ control: PlaybackControl, blocks: Int
    ) -> [Float] {
        var left = [Float](repeating: 0, count: block)
        var right = [Float](repeating: 0, count: block)
        var output: [Float] = []
        for _ in 0..<blocks {
            left.withUnsafeMutableBufferPointer { leftOut in
                right.withUnsafeMutableBufferPointer { rightOut in
                    renderer.render(
                        control, into: StereoDestination(left: leftOut, right: rightOut))
                }
            }
            output += left
        }
        return output
    }

    private static func control(speed: Double = 1, click: Float = 0) -> PlaybackControl {
        var control = PlaybackControl()
        control.isPlaying = true
        control.speed = speed
        control.clickVolume = click
        return control
    }

    /// A take of `count` distinct samples (0.001, 0.002, …), recorded at
    /// `speed` from source frame `start`.
    private static func take(start: Int, count: Int, speed: Double = 1) -> Take {
        Take(samples: (1...count).map { Float($0) / 1_000 }, sourceStart: start, speed: speed)
    }

    @Test func aTakeStartsOnTheSameFrameAsTheClickOnItsBeat() throws {
        // Arrange: a beat and a take both at source frame 22,050
        let clicked = try Self.renderer(seconds: 2)
        clicked.use(BeatList(frames: [22_050]))
        let taken = try Self.renderer(seconds: 2)
        taken.use(TakeList([Self.take(start: 22_050, count: 500)]))

        // Act
        let click = Self.render(clicked, Self.control(click: 1), blocks: 100)
        let take = Self.render(taken, Self.control(), blocks: 100)

        // Assert: the same output frame, to the sample
        let clickStart = click.firstIndex { $0 != 0 }
        let takeStart = take.firstIndex { $0 != 0 }
        #expect(clickStart != nil)
        #expect(takeStart == clickStart)
    }

    @Test func aTakePlaysEverySampleInOrderOnce() throws {
        // Arrange
        let renderer = try Self.renderer(seconds: 2)
        renderer.use(TakeList([Self.take(start: 1_000, count: 3_000)]))

        // Act
        let output = Self.render(renderer, Self.control(), blocks: 100)

        // Assert: 0.001 to 3.000, contiguous across blocks, then silence
        let start = try #require(output.firstIndex { $0 != 0 })
        #expect(Array(output[start..<start + 3_000]) == (1...3_000).map { Float($0) / 1_000 })
        #expect(output[(start + 3_000)...].allSatisfy { $0 == 0 })
    }

    @Test func aTakeRecordedAtHalfSpeedPlaysAtHalfSpeed() throws {
        // Arrange
        let renderer = try Self.renderer(seconds: 2)
        renderer.use(TakeList([Self.take(start: 2_000, count: 2_000, speed: 0.5)]))

        // Act
        let output = Self.render(renderer, Self.control(speed: 0.5), blocks: 100)

        // Assert: every sample, in order
        let start = try #require(output.firstIndex { $0 != 0 })
        #expect(Array(output[start..<start + 2_000]) == (1...2_000).map { Float($0) / 1_000 })
    }

    @Test func aTakeIsSilentAtAnotherSpeed() throws {
        // Arrange: recorded at 75%, played at 100%
        let renderer = try Self.renderer(seconds: 2)
        renderer.use(TakeList([Self.take(start: 1_000, count: 2_000, speed: 0.75)]))

        // Act
        let output = Self.render(renderer, Self.control(), blocks: 100)

        // Assert
        #expect(output.allSatisfy { $0 == 0 })
    }

    @Test func joiningPartWayThroughATakePicksUpWhereTheSongIs() throws {
        // Arrange: a take from frame 0; play from frame 10,000
        let renderer = try Self.renderer(seconds: 2)
        renderer.use(TakeList([Self.take(start: 0, count: 40_000)]))
        var control = Self.control()
        control.seek = SeekRequest(frame: 10_000, generation: 1)

        // Act
        let output = Self.render(renderer, control, blocks: 20)

        // Assert: the first sample heard is the take's 10,001st
        let first = try #require(output.first { $0 != 0 })
        #expect(abs(first - 10.001) < 0.0005)
    }
}
