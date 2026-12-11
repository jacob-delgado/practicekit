import Metronome
import Testing

/// A metronome started over a song without beats takes the song's tempo,
/// and keeps one the person or the speed trainer set since.
struct TempoFromSongTests {
    @Test func theFirstStartTakesTheSongsTempo() {
        // Arrange
        var taken = TempoFromSong()

        // Act
        let tempo = taken.tempo(forSong: 90, metronomeAt: 120)

        // Assert
        #expect(tempo == 90)
    }

    @Test func aStartAfterTheSongSlowedTakesItsTempoAgain() {
        // Arrange
        var taken = TempoFromSong()
        _ = taken.tempo(forSong: 90, metronomeAt: 120)

        // Act
        let tempo = taken.tempo(forSong: 68, metronomeAt: 90)

        // Assert
        #expect(tempo == 68)
    }

    /// A song slowed below the slowest the metronome clicks takes that
    /// slowest, and still follows the song once it speeds up again.
    @Test func aTempoTheMetronomeCantClickIsTakenAsItsNearest() {
        // Arrange: started at a quarter speed, which the metronome can't click
        var taken = TempoFromSong()
        var settings = MetronomeSettings()
        settings.tempoBPM = taken.tempo(forSong: 25, metronomeAt: settings.tempoBPM)

        // Act: started again at full speed
        settings.tempoBPM = taken.tempo(forSong: 100, metronomeAt: settings.tempoBPM)

        // Assert
        #expect(settings.tempoBPM == 100)
    }

    /// The speed trainer stepped it up, or the person tapped a tempo:
    /// stopping and starting the click keeps that.
    @Test func aTempoChangedSinceItTookTheSongsStays() {
        // Arrange
        var taken = TempoFromSong()
        _ = taken.tempo(forSong: 90, metronomeAt: 120)

        // Act
        let tempo = taken.tempo(forSong: 90, metronomeAt: 95)

        // Assert
        #expect(tempo == 95)
    }
}
