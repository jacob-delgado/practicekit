import AudioEngine
import Testing

/// The click played on over the paused song, on the main actor: played
/// on or not, and where the beat lights count it from.
struct PlayedOnCountTests {
    /// Frames a second, few so the counts read plainly.
    private static let rate = 100.0

    /// The click played on from song frame `frame` at time 10.
    private static func playingOn(from frame: Int) -> PlayedOnCount {
        var click = PlayedOnCount.notPlayedOn
        click.playOn(from: frame, at: 10)
        return click
    }

    @Test func aClickPlayedOnCountsOnFromWhereTheSongStoodAtItsSpeed() {
        // Arrange
        var click = PlayedOnCount.notPlayedOn

        // Act
        click.playOn(from: 1_000, at: 10)

        // Assert: two seconds on at half speed, a second of the song, and
        // the player told to play it on
        let heard = click.frameHeard(
            songAt: 1_000, isPlaying: false, at: 12, speed: 0.5, rate: Self.rate)
        #expect(heard == 1_100)
        #expect(click.isPlayedOn)
    }

    /// Play hands the click played on over: the control's flag goes off
    /// with Play's own change, and the lights count the click, wherever
    /// the song waits and as it comes in, until the player reports the
    /// song's own click taking over.
    @Test func playHandsOverAndTheLightsFollowTheClickUntilItHandsOver() {
        // Arrange
        var click = Self.playingOn(from: 1_000)

        // Act: Play
        click.handOver()

        // Assert: the click counted, the song waiting at 1,000 or at a
        // jump's 5,000, or come in there and moving through its opening
        #expect(!click.isPlayedOn)
        for waitingAt in [1_000, 5_000, 5_050] {
            let heard = click.frameHeard(
                songAt: waitingAt, isPlaying: true, at: 11, speed: 1, rate: Self.rate)
            #expect(heard == 1_100)
        }
    }

    @Test func theClickHandedOverTheHandOverIsDone() {
        // Arrange
        var click = Self.playingOn(from: 1_000)
        click.handOver()

        // Act
        click.clickHandedOver()

        // Assert: the lights count the song
        #expect(click == .notPlayedOn)
        let heard = click.frameHeard(
            songAt: 1_050, isPlaying: true, at: 11, speed: 1, rate: Self.rate)
        #expect(heard == 1_050)
    }

    @Test func pausedAfterPlayTheClickHandingOverIsDone() {
        // Arrange
        var click = Self.playingOn(from: 1_000)
        click.handOver()

        // Act
        click.songPaused()

        // Assert: no light while paused with no click
        #expect(click == .notPlayedOn)
        let heard = click.frameHeard(
            songAt: 3_000, isPlaying: false, at: 40, speed: 1, rate: Self.rate)
        #expect(heard == nil)
    }

    @Test func stoppedWhilePausedTheLightsGoOut() {
        // Arrange
        var click = Self.playingOn(from: 1_000)

        // Act
        click.stop()

        // Assert
        #expect(click == .notPlayedOn)
        #expect(!click.isPlayedOn)
    }

    @Test func aJumpWhilePausedCountsFromWhereTheSongJumped() {
        // Arrange
        var click = Self.playingOn(from: 1_000)

        // Act: to 5,000, at time 30
        click.songMoved(to: 5_000, at: 30)

        // Assert: half a second on from there
        let heard = click.frameHeard(
            songAt: 5_000, isPlaying: false, at: 30.5, speed: 1, rate: Self.rate)
        #expect(heard == 5_050)
    }

    @Test func aSpeedChangedCountsOnAtTheNewSpeedFromWhereItWas() {
        // Arrange: a second at full speed, to 1,100
        var click = Self.playingOn(from: 1_000)

        // Act
        click.followSpeed(from: 1, at: 11, rate: Self.rate)

        // Assert: two seconds more at half speed
        let heard = click.frameHeard(
            songAt: 1_000, isPlaying: false, at: 13, speed: 0.5, rate: Self.rate)
        #expect(heard == 1_200)
    }

    @Test func playingOnAlreadyItGoesOnAsItIs() {
        // Arrange
        var click = Self.playingOn(from: 1_000)

        // Act: asked again later, the song moved under it
        click.playOn(from: 4_000, at: 20)

        // Assert: still counted from the first, as the renderer plays it
        let heard = click.frameHeard(
            songAt: 4_000, isPlaying: false, at: 20, speed: 1, rate: Self.rate)
        #expect(heard == 2_000)
    }

    /// Held silent while the metronome clicked, the renderer stopped the
    /// click played on, and plays it on again from where the song stands
    /// as the hold lifts: the lights count from there, not on from where
    /// it first started.
    @Test func theLightsCountAgainFromWhereTheSongStandsAfterAHoldLifts() {
        // Arrange: played on from 1,000 at time 10, the song paused at
        // 1,000
        var click = Self.playingOn(from: 1_000)

        // Act: the hold lifts at time 40
        click.letGo(songAt: 1_000, at: 40)

        // Assert: half a second on from where the song stands, not
        // thirty and a half
        let heard = click.frameHeard(
            songAt: 1_000, isPlaying: false, at: 40.5, speed: 1, rate: Self.rate)
        #expect(heard == 1_050)
    }

    /// Record from paused whose input can't start sets the song playing
    /// and paused again before Play ever hands the click over: the click
    /// plays on, and the lights stay lit with it rather than going out.
    @Test func aRecordThatCantStartLeavesTheLightsCountingTheClickPlayedOn() {
        // Arrange: played on from 1,000 at time 10
        var click = Self.playingOn(from: 1_000)

        // Act: paused again by the Record that couldn't start
        click.songPaused()

        // Assert: still played on, and counted on from where it started
        #expect(click.isPlayedOn)
        let heard = click.frameHeard(
            songAt: 1_000, isPlaying: false, at: 12, speed: 1, rate: Self.rate)
        #expect(heard == 1_200)
    }
}
