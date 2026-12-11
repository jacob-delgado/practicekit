import Audio
import AudioEngine
import Foundation
import Library
import Testing

/// The song's click played on over the paused song, in its own callback,
/// and handed to the song's own click at Play.
struct ClickPreviewTests {
    private static let rate = 44_100.0
    private static let block = 512
    /// A beat every half second, 120 BPM, from a quarter second in.
    private static let beats = Array(stride(from: 11_025, to: 441_000, by: 22_050))

    /// A renderer over ten seconds of silent stems with ``beats``.
    private static func renderer() throws -> PracticeRenderer {
        let silence = [Float](repeating: 0, count: Int(10 * rate))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        let renderer = try PracticeRenderer(stems: stems)
        renderer.use(BeatList(frames: beats))
        return renderer
    }

    /// Paused at `frame`, the song's click on, at `speed`.
    private static func paused(at frame: Int, speed: Double = 1) -> PlaybackControl {
        var control = PlaybackControl()
        control.speed = speed
        control.clickVolume = 1
        control.seek = SeekRequest(frame: frame, generation: 1)
        return control
    }

    /// The left channel of `blocks` blocks under `control`.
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

    /// The frames where a click starts.
    private static func onsets(in output: [Float]) -> [Int] {
        output.indices.filter { output[$0] != 0 && ($0 == 0 || output[$0 - 1] == 0) }
            .reduce(into: [Int]()) { found, frame in
                if let last = found.last, frame - last < 2_000 { return }
                found.append(frame)
            }
    }

    @Test func aPausedSongClicksOnItsBeatsFromWhereItStands() throws {
        // Arrange: paused 30,000 frames in
        let renderer = try Self.renderer()
        var control = Self.paused(at: 30_000)

        // Act
        control.previewsClick = true
        let onsets = Self.onsets(in: Self.render(renderer, control, blocks: 200))

        // Assert: its next beats, as if it played on, and the song still
        let expected = [33_075, 55_125, 77_175, 99_225, 121_275].map { $0 - 30_000 }
        #expect(onsets == expected)
        #expect(renderer.playhead().frame == 30_000)
    }

    @Test func atHalfSpeedTheClicksSpreadAsTheSongWould() throws {
        // Arrange
        let renderer = try Self.renderer()
        var control = Self.paused(at: 30_000, speed: 0.5)

        // Act
        control.previewsClick = true
        let onsets = Self.onsets(in: Self.render(renderer, control, blocks: 200))

        // Assert: half a second of song a second of output
        #expect(onsets == [6_150, 50_250, 94_350])
    }

    @Test func playLandsTheSongsOwnClickOnTheNextOneWithNoGapAndNoDouble() throws {
        // Arrange: clicking while paused for 60 blocks, mid-beat
        let renderer = try Self.renderer()
        var control = Self.paused(at: 30_000)
        control.previewsClick = true
        let before = Self.render(renderer, control, blocks: 60)

        // Act: Play, the song's click on
        control.isPlaying = true
        control.previewsClick = false
        let after = Self.render(renderer, control, blocks: 120)

        // Assert: one click every half second throughout, give or take
        // a frame or two
        let onsets = Self.onsets(in: before + after)
        let gaps = zip(onsets.dropFirst(), onsets).map { $0 - $1 }
        #expect(onsets.count == 5)
        #expect(onsets.first == 3_075)
        #expect(gaps.allSatisfy { abs($0 - 22_050) <= 2 })
    }

    @Test func playStartsTheSongWhereItWasPausedWaitingForTheClick() throws {
        // Arrange
        let renderer = try Self.renderer()
        var control = Self.paused(at: 30_000)
        control.previewsClick = true
        _ = Self.render(renderer, control, blocks: 60)

        // Act: Play, then a second more
        control.isPlaying = true
        _ = Self.render(renderer, control, blocks: 60)

        // Assert: held until 44,100 output frames in, the song 3,075 frames
        // before its next beat, then played from where it paused
        let played = 120 * Self.block - 44_100
        #expect(abs(renderer.playhead().frame - Double(30_000 + played)) <= 2)
    }

    @Test func turnedOffItsClicksStop() throws {
        // Arrange
        let renderer = try Self.renderer()
        var control = Self.paused(at: 30_000)
        control.previewsClick = true
        _ = Self.render(renderer, control, blocks: 10)

        // Act
        control.previewsClick = false
        let onsets = Self.onsets(in: Self.render(renderer, control, blocks: 200))

        // Assert
        #expect(onsets.isEmpty)
    }

    @Test func aSongWhoseClickIsOffNeverClicksPaused() throws {
        // Arrange
        let renderer = try Self.renderer()
        var control = Self.paused(at: 30_000)
        control.clickVolume = 0

        // Act
        control.previewsClick = true
        let onsets = Self.onsets(in: Self.render(renderer, control, blocks: 200))

        // Assert
        #expect(onsets.isEmpty)
    }
}
