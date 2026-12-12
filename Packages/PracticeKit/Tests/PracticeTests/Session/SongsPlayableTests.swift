import Practice
import Testing

/// Whether a step's song can play now, and how.
struct SongsPlayableTests {
    private static let click = SongsPlayable.ClickInstead(bpm: 80, fullSpeedBPM: 92)

    @Test func aStepWithNoSongPlaysNone() {
        // Arrange
        let songs = SongsPlayable(playable: ["A"])

        // Act
        let step = songs.playability(ofSongAt: nil, for: .song)

        // Assert
        #expect(step == .noSong)
        #expect(!step.blocksRuns)
    }

    @Test func aSongWithItsTracksPlays() {
        // Arrange
        let songs = SongsPlayable(playable: ["A"])

        // Act
        let step = songs.playability(ofSongAt: "A", for: .song)

        // Assert
        #expect(step == .playable)
        #expect(!step.blocksRuns)
    }

    @Test func aSongWhoseTracksWentCantPlay() {
        // Arrange
        var songs = SongsPlayable(playable: ["A", "B"])

        // Act: deleted on another screen
        songs.libraryChanged(playable: ["B"])

        // Assert
        #expect(songs.playability(ofSongAt: "A", for: .song) == .gone)
        #expect(songs.playability(ofSongAt: "A", for: .song).blocksRuns)
    }

    @Test func aSongThePlayerCouldntOpenCantPlayUntilItDoes() {
        // Arrange
        var songs = SongsPlayable(playable: ["A"])

        // Act
        songs.playerFailed("A")
        let failed = songs.playability(ofSongAt: "A", for: .song)
        songs.playerOpened("A")
        let opened = songs.playability(ofSongAt: "A", for: .song)

        // Assert
        #expect(failed == .couldNotOpen)
        #expect(failed.blocksRuns)
        #expect(opened == .playable)
    }

    @Test func aSongWithItsTracksGonePlaysWithTheClickChosen() {
        // Arrange
        var songs = SongsPlayable(playable: [])

        // Act
        songs.playWithClick(Self.click, forSongAt: "A")

        // Assert: and so can play
        #expect(songs.playability(ofSongAt: "A", for: .song) == .withClick(Self.click))
        #expect(!songs.playability(ofSongAt: "A", for: .song).blocksRuns)
    }

    @Test func aStepForListeningHasNoClickInPlaceOfTheSong() {
        // Arrange
        var songs = SongsPlayable(playable: [])
        songs.playWithClick(Self.click, forSongAt: "A")

        // Act: Hear It
        let step = songs.playability(ofSongAt: "A", for: .hearIt)

        // Assert
        #expect(step == .gone)
    }

    @Test func aSongImportedAgainPlaysItsTracksAndNotTheClick() {
        // Arrange
        var songs = SongsPlayable(playable: [])
        songs.playWithClick(Self.click, forSongAt: "A")

        // Act
        songs.libraryChanged(playable: ["A"])

        // Assert
        #expect(songs.playability(ofSongAt: "A", for: .song) == .playable)
    }

    @Test func theClickPlaysOnlyTheSongItWasChosenFor() {
        // Arrange
        var songs = SongsPlayable(playable: [])

        // Act
        songs.playWithClick(Self.click, forSongAt: "A")

        // Assert
        #expect(songs.playability(ofSongAt: "B", for: .song) == .gone)
    }
}
