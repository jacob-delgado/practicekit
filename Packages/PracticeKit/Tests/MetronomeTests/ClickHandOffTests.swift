import Metronome
import Testing

struct ClickHandOffTests {
    @Test(arguments: [false, true])
    func withNoSongsBeatsItIsTheMetronome(isRunning: Bool) {
        // Act
        let read = ClickHandOff(song: nil, metronomeIsRunning: isRunning)

        // Assert
        #expect(read == .metronome(isRunning: isRunning))
    }

    @Test(arguments: [(false, false), (true, false), (false, true), (true, true)])
    func aSongWithoutBeatsFoundIsTheMetronomes(isPlaying: Bool, isRunning: Bool) {
        // Arrange: still sought, or none found
        let song = ClickHandOff.Song(beatsFound: false, isPlaying: isPlaying, clickIsOn: false)

        // Act
        let read = ClickHandOff(song: song, metronomeIsRunning: isRunning)

        // Assert
        #expect(read == .metronomeBesideASongWithoutBeats(isRunning: isRunning))
    }

    @Test(arguments: [(false, false), (true, false), (false, true), (true, true)])
    func aSongPlayingOnItsBeatsShowsItsClick(clickIsOn: Bool, metronomeIsRunning: Bool) {
        // Arrange
        let song = ClickHandOff.Song(isPlaying: true, clickIsOn: clickIsOn)

        // Act
        let read = ClickHandOff(song: song, metronomeIsRunning: metronomeIsRunning)

        // Assert
        #expect(read == .songPlaying(clickIsOn: clickIsOn, metronomeAlsoClicks: metronomeIsRunning))
    }

    @Test(arguments: [false, true])
    func aPausedSongWithTheMetronomeOffShowsItsClick(clickIsOn: Bool) {
        // Arrange
        let song = ClickHandOff.Song(isPlaying: false, clickIsOn: clickIsOn)

        // Act
        let read = ClickHandOff(song: song, metronomeIsRunning: false)

        // Assert
        #expect(read == .songPaused(clickIsOn: clickIsOn))
    }

    @Test(arguments: [false, true])
    func theMetronomeRunningOverAPausedSongIsShown(songClickIsOn: Bool) {
        // Arrange
        let song = ClickHandOff.Song(isPlaying: false, clickIsOn: songClickIsOn)

        // Act
        let read = ClickHandOff(song: song, metronomeIsRunning: true)

        // Assert
        #expect(read == .metronomeOverPausedSong(songClickIsOn: songClickIsOn))
    }

    @Test(arguments: [
        (ClickHandOff.metronome(isRunning: false), false),
        (.metronome(isRunning: true), true),
        (.metronomeBesideASongWithoutBeats(isRunning: false), false),
        (.metronomeBesideASongWithoutBeats(isRunning: true), true),
        (.songPlaying(clickIsOn: false, metronomeAlsoClicks: true), false),
        (.songPlaying(clickIsOn: true, metronomeAlsoClicks: false), true),
        (.songPaused(clickIsOn: false), false),
        (.songPaused(clickIsOn: true), true),
        (.metronomeOverPausedSong(songClickIsOn: false), true),
    ])
    func theButtonSaysStopWhileTheClickShownIsOn(handOff: ClickHandOff, isClicking: Bool) {
        // Act
        let says = handOff.isClicking

        // Assert
        #expect(says == isClicking)
    }

    @Test(arguments: [
        (ClickHandOff.metronome(isRunning: true), false),
        (.metronomeBesideASongWithoutBeats(isRunning: false), false),
        (.songPlaying(clickIsOn: false, metronomeAlsoClicks: false), true),
        (.songPaused(clickIsOn: false), true),
        (.metronomeOverPausedSong(songClickIsOn: true), false),
    ])
    func theBarShowsOneTempo(handOff: ClickHandOff, songs: Bool) {
        // Act
        let shown = handOff.showsTheSongsClick

        // Assert
        #expect(shown == songs)
    }

    @Test(arguments: [
        (ClickHandOff.metronome(isRunning: false), [ClickHandOff.Change.startMetronome]),
        (.metronome(isRunning: true), [.stopMetronome]),
    ])
    func withNoSongsBeatsAPressStartsOrStopsTheMetronome(
        handOff: ClickHandOff, changes: [ClickHandOff.Change]
    ) {
        // Act
        let pressed = handOff.pressed()

        // Assert
        #expect(pressed == changes)
    }

    @Test(arguments: [
        (
            ClickHandOff.metronomeBesideASongWithoutBeats(isRunning: false),
            [ClickHandOff.Change.startMetronomeAtTheSongsTempo]
        ),
        (.metronomeBesideASongWithoutBeats(isRunning: true), [.stopMetronome]),
    ])
    func besideASongWithoutBeatsAPressStartsTheMetronomeAtItsTempoOrStopsIt(
        handOff: ClickHandOff, changes: [ClickHandOff.Change]
    ) {
        // Act
        let pressed = handOff.pressed()

        // Assert
        #expect(pressed == changes)
    }

    @Test(arguments: [
        (
            ClickHandOff.songPlaying(clickIsOn: false, metronomeAlsoClicks: false),
            [ClickHandOff.Change.turnSongClickOn]
        ),
        (.songPlaying(clickIsOn: true, metronomeAlsoClicks: true), [.turnSongClickOff]),
        (.songPaused(clickIsOn: true), [.turnSongClickOff]),
    ])
    func overASongsBeatsAPressTurnsItsClickOnOrOff(
        handOff: ClickHandOff, changes: [ClickHandOff.Change]
    ) {
        // Act
        let pressed = handOff.pressed()

        // Assert
        #expect(pressed == changes)
    }

    @Test func aPressOnAPausedSongWhoseClickIsOffStartsAPlainClick() {
        // Arrange: the song's own click would sound only once it plays
        let handOff = ClickHandOff.songPaused(clickIsOn: false)

        // Act
        let pressed = handOff.pressed()

        // Assert
        #expect(pressed == [.startMetronomeAtTheSongsTempo])
    }

    @Test(arguments: [
        ClickHandOff.songPaused(clickIsOn: false),
        .metronomeBesideASongWithoutBeats(isRunning: false),
    ])
    func inAStepAPressOverAPausedSongClicksAtTheStepsTempo(handOff: ClickHandOff) {
        // Act: in a step whose bar says "This step plays at 80 BPM"
        let pressed = handOff.pressed(inAStepAt: 80)

        // Assert: the 80 promised, not the song's tempo
        #expect(pressed == [.startMetronomeAtTheStepsTempo(bpm: 80)])
    }

    @Test(arguments: [
        (ClickHandOff.metronome(isRunning: false), [ClickHandOff.Change.startMetronome]),
        (.metronomeBesideASongWithoutBeats(isRunning: true), [.stopMetronome]),
        (.songPlaying(clickIsOn: false, metronomeAlsoClicks: false), [.turnSongClickOn]),
        (.songPaused(clickIsOn: true), [.turnSongClickOff]),
    ])
    func inAStepEveryOtherPressIsAsOutsideOne(
        handOff: ClickHandOff, changes: [ClickHandOff.Change]
    ) {
        // Act
        let pressed = handOff.pressed(inAStepAt: 80)

        // Assert: with no song, the metronome's own tempo, the one the bar
        // shows, which the step set
        #expect(pressed == changes)
    }

    @Test(arguments: [
        (true, [ClickHandOff.Change.turnSongClickOff, .stopMetronome]),
        (false, [.stopMetronome]),
    ])
    func stoppingTheMetronomeOverAPausedSongLeavesNoClickOn(
        songClickIsOn: Bool, changes: [ClickHandOff.Change]
    ) {
        // Arrange
        let handOff = ClickHandOff.metronomeOverPausedSong(songClickIsOn: songClickIsOn)

        // Act
        let pressed = handOff.pressed()

        // Assert
        #expect(pressed == changes)
    }

    @Test func aClickAskedForOverASongPlayingIsItsOwn() {
        // Arrange: a step with a tempo begins, or a sound gives the click
        // back, as the song plays on its beats with its click off
        let handOff = ClickHandOff.songPlaying(clickIsOn: false, metronomeAlsoClicks: false)

        // Act
        let changes = handOff.clickAskedFor()

        // Assert: never the metronome beside it
        #expect(changes == [.turnSongClickOn])
    }

    @Test(arguments: [
        (ClickHandOff.songPlaying(clickIsOn: true, metronomeAlsoClicks: false), []),
        (.metronome(isRunning: false), [ClickHandOff.Change.startMetronome]),
        (.metronome(isRunning: true), []),
        (.metronomeBesideASongWithoutBeats(isRunning: false), [.startMetronome]),
        (.songPaused(clickIsOn: true), [.startMetronome]),
        (.metronomeOverPausedSong(songClickIsOn: false), []),
    ])
    func aClickAskedForStartsTheMetronomeUnlessOneIsOn(
        handOff: ClickHandOff, changes: [ClickHandOff.Change]
    ) {
        // Act
        let asked = handOff.clickAskedFor()

        // Assert: a paused song's click takes over once it plays
        #expect(asked == changes)
    }

    @Test(arguments: [false, true])
    func aSongThatStartsPlayingTakesTheClickFromTheMetronome(songClickIsOn: Bool) {
        // Arrange
        let handOff = ClickHandOff(
            song: .init(isPlaying: true, clickIsOn: songClickIsOn), metronomeIsRunning: true)

        // Act
        let changes = handOff.songStartedPlaying()

        // Assert
        #expect(changes == [.stopMetronome, .turnSongClickOn])
    }

    @Test(arguments: [
        ClickHandOff.metronome(isRunning: true),
        .metronomeBesideASongWithoutBeats(isRunning: true),
        .songPlaying(clickIsOn: true, metronomeAlsoClicks: false),
        .songPlaying(clickIsOn: false, metronomeAlsoClicks: false),
    ])
    func aSongStartingWithNoMetronomeBesideItChangesNothing(handOff: ClickHandOff) {
        // Act
        let changes = handOff.songStartedPlaying()

        // Assert
        #expect(changes.isEmpty)
    }

    @Test(arguments: [false, true])
    func overASongPlayingTheMetronomeWindowTurnsItsClickOnOrOff(clickIsOn: Bool) {
        // Arrange: the song plays on its beats, the metronome off
        let handOff = ClickHandOff.songPlaying(clickIsOn: clickIsOn, metronomeAlsoClicks: false)

        // Act
        let pressed = handOff.metronomeWindowPressed()

        // Assert: as ⌘K, never a second click beside the song's
        #expect(pressed == handOff.pressed())
        #expect(pressed == [clickIsOn ? .turnSongClickOff : .turnSongClickOn])
    }

    @Test(arguments: [
        (ClickHandOff.songPlaying(clickIsOn: false, metronomeAlsoClicks: false), true),
        (.songPlaying(clickIsOn: true, metronomeAlsoClicks: false), true),
        (.songPaused(clickIsOn: true), false),
        (.metronomeOverPausedSong(songClickIsOn: true), false),
        (.metronome(isRunning: true), false),
        (.metronomeBesideASongWithoutBeats(isRunning: true), false),
    ])
    func theMetronomeWindowShowsTheClickOfASongPlaying(handOff: ClickHandOff, songs: Bool) {
        // Act
        let shown = handOff.metronomeWindowShowsTheSongsClick

        // Assert
        #expect(shown == songs)
    }

    @Test(arguments: [
        (ClickHandOff.songPlaying(clickIsOn: true, metronomeAlsoClicks: false), true),
        (.songPlaying(clickIsOn: false, metronomeAlsoClicks: false), false),
        (.songPaused(clickIsOn: true), false),
        (.metronomeOverPausedSong(songClickIsOn: false), true),
        (.metronome(isRunning: true), true),
        (.metronome(isRunning: false), false),
    ])
    func theMetronomeWindowSaysStopWhileTheClickItShowsIsOn(
        handOff: ClickHandOff, saysStop: Bool
    ) {
        // Act
        let says = handOff.metronomeWindowSaysStop

        // Assert
        #expect(says == saysStop)
    }

    @Test(arguments: [
        (ClickHandOff.metronome(isRunning: false), [ClickHandOff.Change.startMetronome]),
        (.metronome(isRunning: true), [.stopMetronome]),
        (.metronomeBesideASongWithoutBeats(isRunning: false), [.startMetronome]),
        (.songPaused(clickIsOn: true), [.startMetronome]),
        (.metronomeOverPausedSong(songClickIsOn: true), [.stopMetronome]),
    ])
    func awayFromASongPlayingTheMetronomeWindowStartsOrStopsTheMetronome(
        handOff: ClickHandOff, changes: [ClickHandOff.Change]
    ) {
        // Act
        let pressed = handOff.metronomeWindowPressed()

        // Assert: at the tempo it shows
        #expect(pressed == changes)
    }

    @Test(arguments: [
        ClickHandOff.metronome(isRunning: false), .songPaused(clickIsOn: false),
        .songPlaying(clickIsOn: false, metronomeAlsoClicks: true),
    ])
    func aStepsTempoIsSaidWhileTheClickShownIsOff(handOff: ClickHandOff) {
        // Act
        let said = handOff.stepTempoUnheard(80)

        // Assert
        #expect(said == 80)
    }

    @Test(arguments: [
        ClickHandOff.metronome(isRunning: true), .songPaused(clickIsOn: true),
        .songPlaying(clickIsOn: true, metronomeAlsoClicks: false),
        .metronomeOverPausedSong(songClickIsOn: false),
    ])
    func aStepsTempoIsNotSaidWhileTheButtonSaysStop(handOff: ClickHandOff) {
        // Act
        let said = handOff.stepTempoUnheard(80)

        // Assert: the button's words and its value agree
        #expect(said == nil)
    }

    @Test func withNoStepTempoNothingIsSaid() {
        // Arrange
        let handOff = ClickHandOff.metronome(isRunning: false)

        // Act
        let said = handOff.stepTempoUnheard(nil)

        // Assert
        #expect(said == nil)
    }
}
