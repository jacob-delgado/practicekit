import Audio
import AudioEngine
import Foundation
import Library
import Testing

/// The song's click played on over the paused song, in its own callback.
struct ClickPlayedOnTests {
    @Test func aPausedSongClicksOnItsBeatsFromWhereItStands() throws {
        // Arrange: paused 30,000 frames in
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)

        // Act
        control.isClickPlayedOn = true
        let onsets = clickStarts(in: ClickPlayedOnFixture.render(renderer, control, blocks: 200))

        // Assert: its next beats, as if it played on, and the song still
        let expected = [33_075, 55_125, 77_175, 99_225, 121_275].map { $0 - 30_000 }
        #expect(onsets == expected)
        #expect(renderer.playhead().frame == 30_000)
    }

    /// Past the last beat found, as in a song's last notes ringing out,
    /// a click that is on is still heard.
    @Test func pastTheLastBeatFoundAPausedClickClicksOn() throws {
        // Arrange: beats to 110,250, then four 20,000 apart; paused past
        // them
        let renderer = try ClickPlayedOnFixture.renderer()
        let found =
            Array(stride(from: 0, through: 110_250, by: 22_050)) + [
                130_250, 150_250, 170_250, 190_250,
            ]
        renderer.use(BeatList(frames: found))
        var control = ClickPlayedOnFixture.paused(at: 200_000)

        // Act
        control.isClickPlayedOn = true
        let onsets = clickStarts(in: ClickPlayedOnFixture.render(renderer, control, blocks: 200))

        // Assert: on 20,000 apart from the last
        let expected = [210_250, 230_250, 250_250, 270_250, 290_250].map { $0 - 200_000 }
        #expect(onsets == expected)
    }

    /// Paused at the song's end, its click asked for is heard, as the
    /// button says Stop.
    @Test func pausedAtTheSongsEndItsClickIsStillHeard() throws {
        // Arrange: paused past the last beat, 429,975
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 440_000)

        // Act
        control.isClickPlayedOn = true
        let onsets = clickStarts(in: ClickPlayedOnFixture.render(renderer, control, blocks: 200))

        // Assert: on 22,050 apart from the last
        let expected = [452_025, 474_075, 496_125, 518_175, 540_225].map { $0 - 440_000 }
        #expect(onsets == expected)
    }

    @Test func atHalfSpeedTheClicksSpreadAsTheSongWould() throws {
        // Arrange
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000, speed: 0.5)

        // Act
        control.isClickPlayedOn = true
        let onsets = clickStarts(in: ClickPlayedOnFixture.render(renderer, control, blocks: 200))

        // Assert: half a second of song a second of output
        #expect(onsets == [6_150, 50_250, 94_350])
    }

    @Test func turnedOffItsClicksStop() throws {
        // Arrange
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.isClickPlayedOn = true
        _ = ClickPlayedOnFixture.render(renderer, control, blocks: 10)

        // Act
        control.isClickPlayedOn = false
        let onsets = clickStarts(in: ClickPlayedOnFixture.render(renderer, control, blocks: 200))

        // Assert
        #expect(onsets.isEmpty)
    }

    @Test func aSongWhoseClickIsOffNeverClicksPaused() throws {
        // Arrange
        let renderer = try ClickPlayedOnFixture.renderer()
        var control = ClickPlayedOnFixture.paused(at: 30_000)
        control.clickVolume = 0

        // Act
        control.isClickPlayedOn = true
        let onsets = clickStarts(in: ClickPlayedOnFixture.render(renderer, control, blocks: 200))

        // Assert
        #expect(onsets.isEmpty)
    }
}
