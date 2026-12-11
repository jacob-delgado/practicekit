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
