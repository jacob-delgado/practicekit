import Metronome
import Testing

/// A metronome started over a song without beats takes the song's tempo,
/// follows the song's speed while it keeps that tempo, and keeps one the
/// person or the speed trainer set since.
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

    /// A song slowed to a quarter keeps its true tempo, which the click
    /// plays twice a beat, and still follows the song once it speeds up.
    @Test func aSongSlowedBelowTheSlowestTempoKeepsItsTrueTempo() {
        // Arrange: started at a quarter speed
        var taken = TempoFromSong()
        var settings = MetronomeSettings()

        // Act: started there, then again at full speed
        settings.tempoBPM = taken.tempo(forSong: 23, metronomeAt: settings.tempoBPM)
        let slowed = settings.tempoBPM
        settings.tempoBPM = taken.tempo(forSong: 92, metronomeAt: settings.tempoBPM)

        // Assert
        #expect(slowed == 23)
        #expect(settings.tempoBPM == 92)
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

    /// The song slowed from 90 to 81 BPM while the metronome holds the
    /// tempo it took: the click follows, and again after that.
    @Test func aSpeedChangeMovesATempoTakenFromTheSong() {
        // Arrange
        var taken = TempoFromSong()
        let started = taken.tempo(forSong: 90, metronomeAt: 120)

        // Act
        let slowed = taken.following(song: 81, metronomeAt: started)
        let slowedAgain = taken.following(song: 72, metronomeAt: slowed ?? started)

        // Assert
        #expect(slowed == 81)
        #expect(slowedAgain == 72)
    }

    /// A tempo the person or the trainer set since it took the song's,
    /// or a metronome that never took it: the speed leaves it be.
    @Test(arguments: [(Double?.some(90), 95.0), (nil, 120)])
    func aSpeedChangeLeavesATempoNotTakenFromTheSong(startedAt song: Double?, now: Double) {
        // Arrange
        var taken = TempoFromSong()
        if let song { _ = taken.tempo(forSong: song, metronomeAt: 120) }

        // Act
        let followed = taken.following(song: 81, metronomeAt: now)

        // Assert
        #expect(followed == nil)
    }
}
