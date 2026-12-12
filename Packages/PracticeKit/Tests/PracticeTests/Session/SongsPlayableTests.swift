import Practice
import Testing

/// Whether a step's song can play now, and how.
struct SongsPlayableTests {
    private static let click = SongsPlayable.ClickInstead(bpm: 80, fullSpeedBPM: 92)

    @Test func aStepWithNoSongPlaysNone() {
        // Arrange
        let songs = SongsPlayable(playable: ["A"])

        // Act
        let step = songs.stepSong(at: nil, countsRuns: true)

        // Assert
        #expect(step == .none)
        #expect(!step.cantPlay)
    }

    @Test func aSongWithItsTracksPlays() {
        // Arrange
        let songs = SongsPlayable(playable: ["A"])

        // Act
        let step = songs.stepSong(at: "A", countsRuns: true)

        // Assert
        #expect(step == .playable)
        #expect(!step.cantPlay)
    }

    @Test func aSongWhoseTracksWentCantPlay() {
        // Arrange
        var songs = SongsPlayable(playable: ["A", "B"])

        // Act: deleted on another screen
        songs.libraryChanged(playable: ["B"])

        // Assert
        #expect(songs.stepSong(at: "A", countsRuns: true) == .gone)
        #expect(songs.stepSong(at: "A", countsRuns: true).cantPlay)
    }

    @Test func aSongThePlayerCouldntOpenCantPlayUntilItDoes() {
        // Arrange
        var songs = SongsPlayable(playable: ["A"])

        // Act
        songs.playerFailed("A")
        let failed = songs.stepSong(at: "A", countsRuns: true)
        songs.playerOpened("A")
        let opened = songs.stepSong(at: "A", countsRuns: true)

        // Assert
        #expect(failed == .couldNotOpen)
        #expect(failed.cantPlay)
        #expect(opened == .playable)
    }

    @Test func aSongWithItsTracksGonePlaysWithTheClickChosen() {
        // Arrange
        var songs = SongsPlayable(playable: [])

        // Act
        songs.playWithClick("A", Self.click)

        // Assert: and so can play
        #expect(songs.stepSong(at: "A", countsRuns: true) == .withClick(Self.click))
        #expect(!songs.stepSong(at: "A", countsRuns: true).cantPlay)
    }

    @Test func aStepForListeningHasNoClickInPlaceOfTheSong() {
        // Arrange
        var songs = SongsPlayable(playable: [])
        songs.playWithClick("A", Self.click)

        // Act: Hear It
        let step = songs.stepSong(at: "A", countsRuns: false)

        // Assert
        #expect(step == .gone)
    }

    @Test func aSongImportedAgainPlaysItsTracksAndNotTheClick() {
        // Arrange
        var songs = SongsPlayable(playable: [])
        songs.playWithClick("A", Self.click)

        // Act
        songs.libraryChanged(playable: ["A"])

        // Assert
        #expect(songs.stepSong(at: "A", countsRuns: true) == .playable)
    }

    @Test func theClickPlaysOnlyTheSongItWasChosenFor() {
        // Arrange
        var songs = SongsPlayable(playable: [])

        // Act
        songs.playWithClick("A", Self.click)

        // Assert
        #expect(songs.stepSong(at: "B", countsRuns: true) == .gone)
    }
}
