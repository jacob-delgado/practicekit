import Metronome
import Testing

/// Song Tempo turning the song's own click on to hear the tempo chosen,
/// and putting back what it changed as it closes.
struct SongClickTryoutTests {
    private static let pausedWithBeats = ClickHandOff.Song(
        beatsFound: true, isPlaying: false, click: .off)

    @Test func besideTheMetronomeTheSongsClickTakesOverAndClosingPutsTheMetronomeBack() {
        // Arrange: the metronome beside a paused song with found beats
        let opened = ClickHandOff(song: Self.pausedWithBeats, metronomeIsRunning: true)
        let tryout = SongClickTryout(opened, clickIsOn: false)
        var paused = Self.pausedWithBeats
        paused.click = .on

        // Act: closed with nothing changed
        let closing = tryout.ended(
            ClickHandOff(song: paused, metronomeIsRunning: false), clickIsOn: true)

        // Assert
        #expect(tryout.changes == [.stopMetronome, .turnSongClickOn])
        #expect(closing == [.turnSongClickOff, .startMetronome])
    }

    @Test func aClickOnAlreadyIsLeftAsItIs() {
        // Arrange
        var song = Self.pausedWithBeats
        song.click = .on
        let opened = ClickHandOff(song: song, metronomeIsRunning: false)

        // Act
        let tryout = SongClickTryout(opened, clickIsOn: true)

        // Assert
        #expect(tryout.changes.isEmpty)
        #expect(tryout.ended(opened, clickIsOn: true).isEmpty)
    }

    @Test func aClickTheSheetTurnedOnGoesOffAsItCloses() {
        // Arrange: a paused song, no metronome
        let opened = ClickHandOff(song: Self.pausedWithBeats, metronomeIsRunning: false)
        let tryout = SongClickTryout(opened, clickIsOn: false)
        var song = Self.pausedWithBeats
        song.click = .on

        // Act
        let closing = tryout.ended(
            ClickHandOff(song: song, metronomeIsRunning: false), clickIsOn: true)

        // Assert
        #expect(tryout.changes == [.turnSongClickOn])
        #expect(closing == [.turnSongClickOff])
    }

    @Test func aClickThePersonTurnedOffInTheSheetStaysOffAndTheMetronomeWithIt() {
        // Arrange: the sheet took over from the metronome
        let opened = ClickHandOff(song: Self.pausedWithBeats, metronomeIsRunning: true)
        let tryout = SongClickTryout(opened, clickIsOn: false)

        // Act: the person turned it off before closing
        let closing = tryout.ended(
            ClickHandOff(song: Self.pausedWithBeats, metronomeIsRunning: false), clickIsOn: false)

        // Assert
        #expect(closing.isEmpty)
    }

    @Test func closedAsTheSongPlaysItsClickGoesOffAndTheMetronomeStaysStopped() {
        // Arrange: the sheet took over from the metronome; the song played
        let opened = ClickHandOff(song: Self.pausedWithBeats, metronomeIsRunning: true)
        let tryout = SongClickTryout(opened, clickIsOn: false)
        let playing = ClickHandOff.Song(beatsFound: true, isPlaying: true, click: .on)

        // Act
        let closing = tryout.ended(
            ClickHandOff(song: playing, metronomeIsRunning: false), clickIsOn: true)

        // Assert: the song took the click as it played, as it would have
        #expect(closing == [.turnSongClickOff])
    }
}
