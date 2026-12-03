import Audio
import AudioEngine
import Foundation
import Library
import Testing

struct SongClickTests {
    private static let rate = 44_100.0
    private static let block = 512

    /// A renderer over `seconds` of silent stems, with beats at `beats` (frames).
    private static func renderer(seconds: Double, beats: [Int]) throws -> PracticeRenderer {
        let silence = [Float](repeating: 0, count: Int(seconds * rate))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        let renderer = try PracticeRenderer(stems: stems)
        renderer.use(BeatList(frames: beats))
        return renderer
    }

    /// The output frames where a click starts, over `blocks` blocks.
    private static func onsets(
        _ renderer: PracticeRenderer, _ control: PlaybackControl, blocks: Int
    ) -> [Int] {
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
        return output.indices.filter { output[$0] != 0 && ($0 == 0 || output[$0 - 1] == 0) }
            .reduce(into: [Int]()) { found, frame in
                if let last = found.last, frame - last < 2_000 { return }
                found.append(frame)
            }
    }

    private static func control(speed: Double) -> PlaybackControl {
        var control = PlaybackControl()
        control.isPlaying = true
        control.speed = speed
        control.clickVolume = 1
        return control
    }

    @Test func clicksAreExactlyAsFarApartAsTheBeats() throws {
        // Arrange: beats one second apart
        let renderer = try Self.renderer(seconds: 4, beats: [22_050, 66_150, 110_250])

        // Act
        let onsets = Self.onsets(renderer, Self.control(speed: 1), blocks: 300)

        // Assert: sample-accurate spacing; never before its beat
        #expect(onsets.count == 3)
        #expect(zip(onsets.dropFirst(), onsets).allSatisfy { $0 - $1 == 44_100 })
        #expect((onsets.first ?? 0) >= 22_050)
    }

    @Test func atHalfSpeedTheClicksSpreadWithTheSong() throws {
        // Arrange
        let renderer = try Self.renderer(seconds: 4, beats: [22_050, 66_150])

        // Act
        let onsets = Self.onsets(renderer, Self.control(speed: 0.5), blocks: 500)

        // Assert: a second of song is two seconds of output, give or take a frame
        #expect(onsets.count == 2)
        #expect(abs((onsets.last ?? 0) - (onsets.first ?? 0) - 88_200) <= 1)
    }

    @Test func aClickAtNoVolumeIsSilent() throws {
        // Arrange
        let renderer = try Self.renderer(seconds: 2, beats: [4_410, 48_510])
        var control = Self.control(speed: 1)
        control.clickVolume = 0

        // Act & Assert
        #expect(Self.onsets(renderer, control, blocks: 150).isEmpty)
    }
}
