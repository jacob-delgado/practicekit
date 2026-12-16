import Practice
import PracticeVocabulary
import Testing

/// The song "A" names in these tests.
private let songA = SongID()
/// The song "B" names in these tests.
private let songB = SongID()

/// Whether a step's song can play now, and how.
struct SongsPlayableTests {
    private static let click = SongsPlayable.ClickInstead(bpm: 80, fullSpeedBPM: 92)

    @Test func aStepWithNoSongPlaysNone() {
        // Arrange
        let songs = SongsPlayable(playable: [songA])

        // Act
        let step = songs.playability(ofSong: nil, for: .song)

        // Assert
        #expect(step == .noSong)
        #expect(!step.blocksRuns)
    }

    @Test func aSongWithItsTracksPlays() {
        // Arrange
        let songs = SongsPlayable(playable: [songA])

        // Act
        let step = songs.playability(ofSong: songA, for: .song)

        // Assert
        #expect(step == .playable)
        #expect(!step.blocksRuns)
    }

    @Test func aSongWhoseTracksWentCantPlay() {
        // Arrange
        var songs = SongsPlayable(playable: [songA, songB])

        // Act: deleted on another screen
        songs.libraryChanged(playable: [songB])

        // Assert
        #expect(songs.playability(ofSong: songA, for: .song) == .gone)
        #expect(songs.playability(ofSong: songA, for: .song).blocksRuns)
    }

    @Test func aSongThePlayerCouldntOpenCantPlayUntilItDoes() {
        // Arrange
        var songs = SongsPlayable(playable: [songA])

        // Act
        songs.playerFailed(songA)
        let failed = songs.playability(ofSong: songA, for: .song)
        songs.playerOpened(songA)
        let opened = songs.playability(ofSong: songA, for: .song)

        // Assert
        #expect(failed == .couldNotOpen)
        #expect(failed.blocksRuns)
        #expect(opened == .playable)
    }

    @Test func aSongWithItsTracksGonePlaysWithTheClickChosen() {
        // Arrange
        var songs = SongsPlayable(playable: [])

        // Act
        songs.playWithClick(Self.click, forSong: songA)

        // Assert: and so can play
        #expect(songs.playability(ofSong: songA, for: .song) == .withClick(Self.click))
        #expect(!songs.playability(ofSong: songA, for: .song).blocksRuns)
    }

    @Test func aStepForListeningHasNoClickInPlaceOfTheSong() {
        // Arrange
        var songs = SongsPlayable(playable: [])
        songs.playWithClick(Self.click, forSong: songA)

        // Act: Hear It
        let step = songs.playability(ofSong: songA, for: .hearIt)

        // Assert
        #expect(step == .gone)
    }

    @Test func aSongImportedAgainPlaysItsTracksAndNotTheClick() {
        // Arrange
        var songs = SongsPlayable(playable: [])
        songs.playWithClick(Self.click, forSong: songA)

        // Act
        songs.libraryChanged(playable: [songA])

        // Assert
        #expect(songs.playability(ofSong: songA, for: .song) == .playable)
    }

    @Test func theClickPlaysOnlyTheSongItWasChosenFor() {
        // Arrange
        var songs = SongsPlayable(playable: [])

        // Act
        songs.playWithClick(Self.click, forSong: songA)

        // Assert
        #expect(songs.playability(ofSong: songB, for: .song) == .gone)
    }
}
