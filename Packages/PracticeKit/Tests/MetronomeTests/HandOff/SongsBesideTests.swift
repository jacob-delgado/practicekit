import Metronome
import Testing

/// The songs open beside the metronome, a window each.
struct SongsBesideTests {
    private final class Song {}

    @Test func theSongOpenedLastIsBeside() {
        // Arrange
        let (first, second) = (Song(), Song())
        var songs = SongsBeside<Song>()

        // Act
        songs.open(first)
        songs.open(second)

        // Assert
        #expect(songs.last === second)
    }

    @Test func closingTheLastFallsBackToTheOneOpenedBefore() {
        // Arrange
        let (first, second) = (Song(), Song())
        var songs = SongsBeside<Song>()
        songs.open(first)
        songs.open(second)

        // Act
        songs.close(second)

        // Assert
        #expect(songs.last === first)
        #expect(songs.all.count == 1)
    }

    @Test func closingAnEarlierOneLeavesTheLast() {
        // Arrange
        let (first, second) = (Song(), Song())
        var songs = SongsBeside<Song>()
        songs.open(first)
        songs.open(second)

        // Act
        songs.close(first)

        // Assert
        #expect(songs.last === second)
        #expect(songs.all.count == 1)
    }

    @Test func aSongShownAgainIsLastAndOpenOnce() {
        // Arrange
        let (first, second) = (Song(), Song())
        var songs = SongsBeside<Song>()
        songs.open(first)
        songs.open(second)

        // Act
        songs.open(first)

        // Assert
        #expect(songs.last === first)
        #expect(songs.all.count == 2)
    }

    /// Which song the metronome started beside as the second plays: 0
    /// and 1 are songs open, 2 one closed since, nil none.
    @Test(arguments: [(nil, true), (0, false), (1, true), (2, true)] as [(Int?, Bool)])
    func theSecondSongPlayingTakesTheClickUnlessStartedBesideAnotherStillOpen(
        startedBeside: Int?, takes: Bool
    ) {
        // Arrange
        let all = [Song(), Song(), Song()]
        var songs = SongsBeside<Song>()
        all.forEach { songs.open($0) }
        songs.metronomeStarted(beside: startedBeside.map { all[$0] })
        songs.close(all[2])

        // Act
        let taken = songs.takesTheClick(all[1])

        // Assert
        #expect(taken == takes)
    }
}
