import Metronome
import Testing

/// A metronome started over a song without beats takes the song's tempo,
/// follows the song's speed while it keeps that tempo, and keeps one the
/// person or the speed trainer set since. Songs "A" and "B".
struct TempoFromSongTests {
    @Test func theFirstStartTakesTheSongsTempo() {
        // Arrange
        var taken = TempoFromSong<String>()

        // Act
        let tempo = taken.tempo(for: "A", playingAt: 90, metronomeAt: 120)

        // Assert
        #expect(tempo == 90)
    }

    @Test func aStartAfterTheSongSlowedTakesItsTempoAgain() {
        // Arrange
        var taken = TempoFromSong<String>()
        _ = taken.tempo(for: "A", playingAt: 90, metronomeAt: 120)

        // Act
        let tempo = taken.tempo(for: "A", playingAt: 68, metronomeAt: 90)

        // Assert
        #expect(tempo == 68)
    }

    /// A song slowed to a quarter keeps its true tempo, which the click
    /// plays twice a beat, and still follows the song once it speeds up.
    @Test func aSongSlowedBelowTheSlowestTempoKeepsItsTrueTempo() {
        // Arrange: started at a quarter speed
        var taken = TempoFromSong<String>()
        var settings = MetronomeSettings()

        // Act: started there, then again at full speed
        settings.tempoBPM = taken.tempo(for: "A", playingAt: 23, metronomeAt: settings.tempoBPM)
        let slowed = settings.tempoBPM
        settings.tempoBPM = taken.tempo(for: "A", playingAt: 92, metronomeAt: settings.tempoBPM)

        // Assert
        #expect(slowed == 23)
        #expect(settings.tempoBPM == 92)
    }

    /// The speed trainer stepped it up, or the person tapped a tempo:
    /// stopping and starting the click keeps that.
    @Test func aTempoChangedSinceItTookTheSongsStays() {
        // Arrange
        var taken = TempoFromSong<String>()
        _ = taken.tempo(for: "A", playingAt: 90, metronomeAt: 120)

        // Act
        let tempo = taken.tempo(for: "A", playingAt: 90, metronomeAt: 95)

        // Assert
        #expect(tempo == 95)
    }

    /// The song slowed from 90 to 81 BPM while the metronome holds the
    /// tempo it took: the click follows, and again after that.
    @Test func aSpeedChangeMovesATempoTakenFromTheSong() {
        // Arrange
        var taken = TempoFromSong<String>()
        let started = taken.tempo(for: "A", playingAt: 90, metronomeAt: 120)

        // Act
        let slowed = taken.following("A", playingAt: 81, metronomeAt: started)
        let slowedAgain = taken.following("A", playingAt: 72, metronomeAt: slowed ?? started)

        // Assert
        #expect(slowed == 81)
        #expect(slowedAgain == 72)
    }

    /// A tempo the person or the trainer set since it took the song's,
    /// or a metronome that never took it: the speed leaves it be.
    @Test(arguments: [(Double?.some(90), 95.0), (nil, 120)])
    func aSpeedChangeLeavesATempoNotTakenFromTheSong(startedAt song: Double?, now: Double) {
        // Arrange
        var taken = TempoFromSong<String>()
        if let song { _ = taken.tempo(for: "A", playingAt: song, metronomeAt: 120) }

        // Act
        let followed = taken.following("A", playingAt: 81, metronomeAt: now)

        // Assert
        #expect(followed == nil)
    }

    /// Another window's song, which the metronome took the same tempo
    /// from before, changes speed: the metronome, at the tempo it took
    /// from song A since, stays.
    @Test func anotherSongsSpeedLeavesATempoTakenFromThisOne() {
        // Arrange: B's tempo taken at 90, then A's, also at 90
        var taken = TempoFromSong<String>()
        let fromB = taken.tempo(for: "B", playingAt: 90, metronomeAt: 120)
        let started = taken.tempo(for: "A", playingAt: 90, metronomeAt: fromB)

        // Act
        let followed = taken.following("B", playingAt: 81, metronomeAt: started)

        // Assert
        #expect(followed == nil)
    }

    /// A tempo the person set after the metronome took song A's: started
    /// beside song B, it takes B's, as a song it never took one from.
    @Test func aStartBesideAnotherSongTakesThatSongsTempo() {
        // Arrange
        var taken = TempoFromSong<String>()
        _ = taken.tempo(for: "A", playingAt: 90, metronomeAt: 120)

        // Act
        let tempo = taken.tempo(for: "B", playingAt: 70, metronomeAt: 95)

        // Assert
        #expect(tempo == 70)
    }

    /// The bar says the metronome follows the song's speed while the
    /// metronome still has the tempo it took from that song, the speed
    /// changed since; not once a tempo was set otherwise, nor for another
    /// song.
    @Test func itFollowsTheSongItTookItsTempoFromUntilItsTempoIsSet() {
        // Arrange: A's tempo taken, then followed as A slowed
        var taken = TempoFromSong<String>()
        let started = taken.tempo(for: "A", playingAt: 90, metronomeAt: 120)
        let slowed = taken.following("A", playingAt: 81, metronomeAt: started) ?? started

        // Act
        let followsA = taken.isFollowing("A", metronomeAt: slowed)
        let followsB = taken.isFollowing("B", metronomeAt: slowed)
        let followsOnceSet = taken.isFollowing("A", metronomeAt: slowed + 5)

        // Assert
        #expect(followsA)
        #expect(!followsB)
        #expect(!followsOnceSet)
    }

    @Test func itFollowsNoSongBeforeItTookATempo() {
        // Arrange
        let taken = TempoFromSong<String>()

        // Act
        let follows = taken.isFollowing("A", metronomeAt: 120)

        // Assert
        #expect(!follows)
    }
}
