import AudioEngine
import Testing

/// The song's own click on the main actor, through the hand-off's steps
/// and the song's events in the order the app tells them: what the
/// player's control is told, and what the beat lights count.
struct SongClickStateTests {
    /// Frames a second, few so the counts read plainly.
    private static let rate = 100.0

    /// On, and played on over the song paused at song frame `frame` at
    /// time 10.
    private static func playingOn(from frame: Int) -> SongClickState {
        var click = SongClickState()
        click.turnOn()
        click.playOn(songAt: frame, at: 10)
        return click
    }

    /// The song frame the lights show at time `now`, the song paused at
    /// `position`.
    private static func lights(
        _ click: SongClickState, paused position: Int, at now: Double
    )
        -> Int?
    {
        click.frameHeard(songAt: position, isPlaying: false, at: now, speed: 1, rate: rate)
    }

    /// Held silent while the metronome clicked, the renderer stopped the
    /// click played on, and plays it on again from where the song stands
    /// as the hold lifts: the lights count from there, not on from where
    /// it first started.
    @Test func aHoldLiftedTheLightsCountFromWhereTheSongStands() {
        // Arrange: played on from 1,000 at time 10, then held
        var click = Self.playingOn(from: 1_000)
        click.hold()

        // Act: let go at time 40, the song still at 1,000
        click.letGo(songAt: 1_000, at: 40)

        // Assert: heard again, half a second on from where the song stands
        #expect(click.heardVolume > 0)
        #expect(Self.lights(click, paused: 1_000, at: 40.5) == 1_050)
    }

    /// Held, the lights are dark: the click isn't heard.
    @Test func heldTheLightsAreDark() {
        // Arrange
        var click = Self.playingOn(from: 1_000)

        // Act
        click.hold()

        // Assert
        #expect(click.heardVolume == 0)
        #expect(Self.lights(click, paused: 1_000, at: 11) == nil)
    }

    /// A run plays the song before its input starts, which hands the
    /// click played on over; the input failing, the song pauses again,
    /// and the click plays on from where the song stands, as the hand-off
    /// last left it.
    @Test func aRunWhoseInputCantStartPlaysTheClickOnAgain() {
        // Arrange: played on from 1,000; the run's Play from the top
        var click = Self.playingOn(from: 1_000)
        click.songPlays()

        // Act: the input fails, then the song pauses at the top
        click.inputFailedToStart(songAt: 0, at: 12)
        click.songPaused()

        // Assert: played on, counted from the top at time 12
        #expect(click.isPlayedOn)
        #expect(Self.lights(click, paused: 0, at: 13) == 100)
    }

    /// Record from paused starts its input before Play; the input
    /// failing, the song is paused again with Play never pressed, and the
    /// click played on goes on as it was, the lights with it.
    @Test func aRecordWhoseInputCantStartLeavesTheClickPlayingOn() {
        // Arrange: played on from 1,000 at time 10
        var click = Self.playingOn(from: 1_000)

        // Act: the input fails, then the song pauses
        click.inputFailedToStart(songAt: 1_000, at: 12)
        click.songPaused()

        // Assert: still played on, counted from where it started
        #expect(click.isPlayedOn)
        #expect(Self.lights(click, paused: 1_000, at: 12) == 1_200)
    }

    /// A click played on but held silent was never heard: Play stops it
    /// before the hand-off lets the hold go as the song starts, so it
    /// doesn't play on from where the song paused, the song waiting for
    /// it, and the lights follow the song.
    @Test func playOverAHeldClickPlayedOnStopsIt() {
        // Arrange: played on from 1,000 at time 10, held
        var click = Self.playingOn(from: 1_000)
        click.hold()

        // Act: Play pressed, the hold let go at time 12, the song at
        // 1,000, then the song plays
        click.playPressed()
        click.letGo(songAt: 1_000, at: 12)
        click.songPlays()

        // Assert: not played on; at time 13 the lights count the song
        // standing at 1,000, not a click played on from 1,000 at 12
        #expect(!click.isPlayedOn)
        let lights = click.frameHeard(
            songAt: 1_000, isPlaying: true, at: 13, speed: 1, rate: Self.rate)
        #expect(lights == 1_000)
    }

    /// Paused once Play has handed over, it is done: the lights go out.
    @Test func playThenPauseTheHandOverIsDone() {
        // Arrange
        var click = Self.playingOn(from: 1_000)
        click.songPlays()

        // Act
        click.songPaused()

        // Assert
        #expect(!click.isPlayedOn)
        #expect(Self.lights(click, paused: 1_000, at: 12) == nil)
    }

    /// Turned off while played on, it stops, and a failed input doesn't
    /// bring it back.
    @Test func turnedOffItStopsForGood() {
        // Arrange: played on, the run's Play, then turned off
        var click = Self.playingOn(from: 1_000)
        click.songPlays()
        click.turnOff()

        // Act
        click.inputFailedToStart(songAt: 0, at: 12)
        click.songPaused()

        // Assert
        #expect(!click.isPlayedOn)
    }
}
