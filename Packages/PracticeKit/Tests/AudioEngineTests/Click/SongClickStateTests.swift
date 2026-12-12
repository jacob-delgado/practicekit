import AudioEngine
import Testing

/// The song's own click on the main actor, through the hand-off's steps
/// and the song's events in the order the app tells them: what the
/// player's control is told, and what the beat lights count.
struct SongClickStateTests {
    /// Frames a second, few so the counts read plainly.
    private static let rate = 100.0

    /// How Play starts the song.
    enum Play: CaseIterable {
        /// Where it stands, or with a jump.
        case atOnce
        /// After a count-in.
        case countedIn
    }

    /// On, and played on over the song paused at song frame `frame` at
    /// time 10.
    private static func playingOn(from frame: Int) -> SongClickState {
        var click = SongClickState()
        click.turnOn()
        do {
            try click.playOn(songAt: frame, at: 10)
        } catch {
            Issue.record("A click that is on, over a paused song, was refused: \(error)")
        }
        return click
    }

    /// The song frame the lights show at time `now`, the song paused at
    /// `position`.
    private static func lights(
        _ click: SongClickState, paused position: Int, at now: Double
    ) -> Int? {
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

    /// A run plays the song, counted in, before its input starts, which
    /// stops the click played on; the input failing, the song pauses
    /// again, and the click plays on from where the song stands, as the
    /// hand-off last left it.
    @Test func aRunWhoseInputCantStartPlaysTheClickOnAgain() {
        // Arrange: played on from 1,000; the run's Play from the top,
        // counted in
        var click = Self.playingOn(from: 1_000)
        click.songCountedIn()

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

    /// The lights the song playing at `position` shows at time `now`.
    private static func lights(
        _ click: SongClickState, playing position: Int, at now: Double
    ) -> Int? {
        click.frameHeard(songAt: position, isPlaying: true, at: now, speed: 1, rate: rate)
    }

    /// A count-in asked for with Play counts the song in itself, and the
    /// song's callback stops the click played on: the lights count the
    /// song standing where it starts, not a click no longer heard.
    @Test func playCountedInTheLightsFollowTheSongNotTheClickPlayedOn() {
        // Arrange: paused at the top, played on from there at time 10
        var click = Self.playingOn(from: 0)

        // Act: Play counted in, two seconds in, the song standing at 0
        click.songCountedIn()

        // Assert
        #expect(Self.lights(click, playing: 0, at: 12) == 0)
    }

    /// Play with a jump hands over to the song from where it jumps to:
    /// the click played on goes on through the wait and over the song's
    /// opening until the song's own click takes over, and the lights count
    /// it, not the beat jumped to.
    @Test func playWithAJumpTheLightsCountTheClickUntilItHandsOver() {
        // Arrange: played on from 1,000 at time 10
        var click = Self.playingOn(from: 1_000)

        // Act: Play into the loop at 5,000, the song waiting there
        click.songPlays()

        // Assert: half a second on, the click played on, from 1,000,
        // with the song waiting or come in and moving
        #expect(Self.lights(click, playing: 5_000, at: 10.5) == 1_050)
        #expect(Self.lights(click, playing: 5_020, at: 10.5) == 1_050)
    }

    /// Once the song's own click is heard taking over, the hand-over is
    /// done: through a loop's rests after, where the song stands where it
    /// stood at Play, the lights count the song, not the click played on
    /// before.
    @Test func theClickHandedOverTheLightsFollowTheSongForGood() {
        // Arrange: paused at the loop's end, 9,000, in its rest; played
        // on, then Play
        var click = Self.playingOn(from: 9_000)
        click.songPlays()

        // Act: the song's click takes over; later, a rest at the loop's end
        click.clickHandedOver()

        // Assert
        #expect(Self.lights(click, playing: 9_000, at: 30) == 9_000)
    }

    /// The hand-off plays on only a click that is on: asked otherwise is
    /// its mistake, refused for it to report, and nothing changes.
    @Test func playedOnWhileOffIsRefused() {
        // Arrange
        var click = SongClickState()

        // Act & Assert
        #expect(throws: SongClickState.Refusal.off) { try click.playOn(songAt: 0, at: 10) }
        #expect(!click.isPlayedOn)
    }

    /// The hand-off plays the click on only over a paused song: asked
    /// while Play has handed it over, or stopped it, is its mistake.
    @Test(arguments: Play.allCases)
    func playedOnWhileTheSongPlaysIsRefused(play: Play) {
        // Arrange: played on, then Play
        var click = Self.playingOn(from: 1_000)
        switch play {
        case .atOnce: click.songPlays()
        case .countedIn: click.songCountedIn()
        }
        let played = click

        // Act & Assert
        #expect(throws: SongClickState.Refusal.songPlays) {
            try click.playOn(songAt: 2_000, at: 12)
        }
        #expect(click == played)
    }
}
