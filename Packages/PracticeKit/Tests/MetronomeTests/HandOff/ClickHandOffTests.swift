import Metronome
import Testing

/// Which click the bar, ⌘K and the Metronome window start and stop, read
/// from what owns the clicks.
struct ClickHandOffTests {
    typealias Song = ClickHandOff.Song

    private static func song(
        playing: Bool, click: Song.Click = .off, beatsFound: Bool = true
    ) -> Song {
        Song(beatsFound: beatsFound, isPlaying: playing, click: click)
    }

    @Test(arguments: [false, true])
    func withNoSongItIsTheMetronome(isRunning: Bool) {
        // Act
        let read = ClickHandOff(song: nil, metronomeIsRunning: isRunning)

        // Assert
        #expect(read == .metronome(isRunning: isRunning))
    }

    @Test(arguments: [(false, false), (true, false), (false, true), (true, true)])
    func aSongWithoutBeatsFoundIsTheMetronomes(isPlaying: Bool, isRunning: Bool) {
        // Arrange: still sought, or none found
        let song = Self.song(playing: isPlaying, beatsFound: false)

        // Act
        let read = ClickHandOff(song: song, metronomeIsRunning: isRunning)

        // Assert: its tempo and controls shown, not the song's
        #expect(read == .metronomeBesideASongWithoutBeats(isRunning: isRunning))
        #expect(!read.showsTheSongsClick)
    }

    @Test(arguments: [Song.Click.off, .on])
    func aSongPlayingOnItsBeatsShowsItsClick(click: Song.Click) {
        // Act
        let read = ClickHandOff(
            song: Self.song(playing: true, click: click), metronomeIsRunning: false)

        // Assert: its tempo shown, which its speed sets, not the metronome's
        #expect(read == .songPlaying(clickIsOn: click == .on))
        #expect(read.showsTheSongsClick)
    }

    @Test(arguments: [Song.Click.off, .on, .playsOn])
    func aPausedSongShowsItsClick(click: Song.Click) {
        // Act
        let read = ClickHandOff(
            song: Self.song(playing: false, click: click), metronomeIsRunning: false)

        // Assert: its tempo shown, which its speed sets, not the metronome's
        #expect(read == .songPaused(click))
        #expect(read.showsTheSongsClick)
    }

    @Test(arguments: [false, true])
    func theMetronomeRunningBesideASongWithBeatsIsShown(isPlaying: Bool) {
        // Act
        let read = ClickHandOff(song: Self.song(playing: isPlaying), metronomeIsRunning: true)

        // Assert: its tempo and controls shown, not the song's
        #expect(read == .metronomeBesideASongWithBeats)
        #expect(!read.showsTheSongsClick)
    }

    @Test(arguments: [(false, true), (true, true), (true, false)])
    func aStepWithATempoOfItsOwnHasTheClickBesideASongNotPlayingOnItsBeats(
        isRunning: Bool, beatsFound: Bool
    ) {
        // Arrange: paused, or playing without beats
        let song = Self.song(playing: !beatsFound, click: .on, beatsFound: beatsFound)

        // Act
        let read = ClickHandOff(song: song, metronomeIsRunning: isRunning, stepTempoBPM: 80)

        // Assert
        #expect(read == .stepsClick(bpm: 80, isRunning: isRunning))
    }

    @Test(arguments: [(Song.Click.on, false), (.off, true)])
    func aSongPlayingOnItsBeatsInAStepHasItsOwnClick(click: Song.Click, isRunning: Bool) {
        // Act
        let read = ClickHandOff(
            song: Self.song(playing: true, click: click), metronomeIsRunning: isRunning,
            stepTempoBPM: 80)

        // Assert: the step's click kept for when it pauses
        #expect(
            read == .songPlayingInAStep(bpm: 80, clickIsOn: click == .on, stepClickIsOn: isRunning))
        #expect(read.stepTempoBesideTheSong == 80)
        #expect(read.holdsTheMetronome)
        #expect(!read.holdsTheSongsOwnClick)
        #expect(read.showsTheSongsClick)
    }

    @Test(arguments: [
        (true, [ClickHandOff.Change.turnSongClickOff, .stopMetronome]),
        (false, [.turnSongClickOn, .startMetronomeAtTheStepsTempo(bpm: 80)]),
    ])
    func aPressWhileTheSongPlaysInAStepTurnsBothClicksOnOrOff(
        clickIsOn: Bool, changes: [ClickHandOff.Change]
    ) {
        // Arrange
        let handOff = ClickHandOff.songPlayingInAStep(
            bpm: 80, clickIsOn: clickIsOn, stepClickIsOn: clickIsOn)

        // Act & Assert: the song's now, the step's at pause
        #expect(handOff.pressed() == changes)
    }

    /// A paused song whose click is on is heard only once it plays: the
    /// button says Start, and the bar says the click comes in then.
    @Test(arguments: [
        (ClickHandOff.songPaused(.on), false), (.songPaused(.playsOn), true),
        (.songPaused(.off), false), (.songPlaying(clickIsOn: true), true),
        (.songPlaying(clickIsOn: false), false), (.metronomeBesideASongWithBeats, true),
        (.stepsClick(bpm: 80, isRunning: false), false),
        (.songPlayingInAStep(bpm: 80, clickIsOn: false, stepClickIsOn: true), false),
        (.songPlayingInAStep(bpm: 80, clickIsOn: true, stepClickIsOn: false), true),
    ])
    func theButtonSaysStopOnlyWhileAClickIsHeard(handOff: ClickHandOff, isClicking: Bool) {
        // Act & Assert
        #expect(handOff.isClicking == isClicking)
    }

    /// The bar's button, ⌘K or the Metronome window's Start or Stop.
    @Test(arguments: [(true, ClickHandOff.Change.turnSongClickOff), (false, .turnSongClickOn)])
    func whileASongPlaysOnItsBeatsAPressTurnsItsOwnClickOnOrOff(
        clickIsOn: Bool, change: ClickHandOff.Change
    ) {
        // Act & Assert: never the metronome over its beats
        #expect(ClickHandOff.songPlaying(clickIsOn: clickIsOn).pressed() == [change])
    }

    @Test(arguments: [
        (
            ClickHandOff.songPaused(.off),
            [ClickHandOff.Change.turnSongClickOn, .playSongClickWhilePaused]
        ),
        (.songPaused(.on), [.playSongClickWhilePaused]),
        (.songPaused(.playsOn), [.stopSongClickWhilePaused, .turnSongClickOff]),
    ])
    func overAPausedSongAPressPlaysItsOwnClickOnOrStopsIt(
        handOff: ClickHandOff, changes: [ClickHandOff.Change]
    ) {
        // Act & Assert: never the metronome over its beats
        #expect(handOff.pressed() == changes)
    }

    /// The song's own click switched off where the song shows it: one
    /// played on over the paused song stops too, so none is left heard
    /// with its switch off.
    @Test(arguments: [
        (
            ClickHandOff.songPaused(.playsOn),
            [ClickHandOff.Change.stopSongClickWhilePaused, .turnSongClickOff]
        ),
        (.songPaused(.on), [.turnSongClickOff]),
        (.songPlaying(clickIsOn: true), [.turnSongClickOff]),
    ])
    func switchedOffASongsClickStopsPlayingOnToo(
        handOff: ClickHandOff, changes: [ClickHandOff.Change]
    ) {
        // Act & Assert
        #expect(handOff.songClickSet(on: false) == changes)
    }

    @Test(arguments: [
        (
            ClickHandOff.stepsClick(bpm: 80, isRunning: false),
            ClickHandOff.Change.startMetronomeAtTheStepsTempo(bpm: 80)
        ),
        (.stepsClick(bpm: 80, isRunning: true), .stopMetronome),
        (.metronomeBesideASongWithoutBeats(isRunning: false), .startMetronomeAtTheSongsTempo),
        (.metronome(isRunning: false), .startMetronome),
        (.metronomeBesideASongWithBeats, .stopMetronome),
    ])
    func awayFromASongsBeatsAPressStartsOrStopsTheMetronome(
        handOff: ClickHandOff, change: ClickHandOff.Change
    ) {
        // Act & Assert
        #expect(handOff.pressed() == [change])
    }

    @Test func aStepsTempoIsSaidWhileItsClickIsOff() {
        // Act & Assert
        #expect(ClickHandOff.stepsClick(bpm: 80, isRunning: false).stepTempoUnheard == 80)
        #expect(ClickHandOff.stepsClick(bpm: 80, isRunning: true).stepTempoUnheard == nil)
        #expect(ClickHandOff.songPaused(.off).stepTempoUnheard == nil)
    }

    @Test func aStepStartsTheMetronomeAtItsTempoAndSaysSo() {
        // Arrange
        let handOff = ClickHandOff(song: nil, metronomeIsRunning: false, stepTempoBPM: 80)

        // Act
        let start = handOff.stepBegan()

        // Assert
        #expect(start.changes == [.startMetronomeAtTheStepsTempo(bpm: 80)])
        #expect(start.started == .metronome)
    }

    @Test func aStepBegunWithTheClickOnStartsNothingAndEndsNothing() {
        // Arrange: the person's click on as the step begins
        let begun = ClickHandOff(song: nil, metronomeIsRunning: true, stepTempoBPM: 80).stepBegan()

        // Act: the step ends
        let ended = ClickHandOff(song: nil, metronomeIsRunning: true).stepEnded(
            started: begun.started)

        // Assert
        #expect(begun.started == .none)
        #expect(ended.isEmpty)
    }

    @Test func aStepNeverTurnsAPausedSongsClickOnOrOff() {
        // Arrange: a song paused with found beats, its click off
        let handOff = ClickHandOff(
            song: Self.song(playing: false), metronomeIsRunning: false, stepTempoBPM: 80)

        // Act
        let changes = handOff.stepBegan().changes + handOff.pressed() + handOff.clickAskedFor()

        // Assert
        #expect(!changes.contains(.turnSongClickOn))
        #expect(!changes.contains(.turnSongClickOff))
    }

    @Test func aSongStartingBesideTheMetronomeTakesTheClick() {
        // Act & Assert
        #expect(
            ClickHandOff.metronomeBesideASongWithBeats.songStartedPlaying()
                == [.stopMetronome, .turnSongClickOn])
        #expect(ClickHandOff.stepsClick(bpm: 80, isRunning: true).songStartedPlaying().isEmpty)
    }

    @Test func aStepBegunAsTheSongPlaysStartsItsClickForThePause() {
        // Arrange
        let handOff = ClickHandOff(
            song: Self.song(playing: true, click: .on), metronomeIsRunning: false,
            stepTempoBPM: 80)

        // Act
        let start = handOff.stepBegan()

        // Assert: held silent until then
        #expect(start.changes == [.startMetronomeAtTheStepsTempo(bpm: 80)])
        #expect(start.started == .metronome)
    }

    /// A lead-in, a sound's click given back, or the person's: whatever
    /// starts the metronome holds the song's own click silent.
    @Test(arguments: [
        (ClickHandOff.metronome(isRunning: true), true),
        (.metronomeBesideASongWithBeats, true),
        (.stepsClick(bpm: 80, isRunning: false), true),
        (.songPlaying(clickIsOn: true), false),
        (.songPaused(.playsOn), false),
        (.metronomeBesideASongWithoutBeats(isRunning: false), false),
    ])
    func theMetronomeClickingHoldsTheSongsOwnSilent(handOff: ClickHandOff, holds: Bool) {
        // Act & Assert
        #expect(handOff.holdsTheSongsOwnClick == holds)
    }
}
