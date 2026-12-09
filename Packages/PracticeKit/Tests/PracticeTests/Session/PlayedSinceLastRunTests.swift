import Practice
import Testing

/// A run is credited with what was played since the last one was marked,
/// not with the loop on as Clean or Miss is pressed.
struct PlayedSinceLastRunTests {
    private static let chorus = PlayedStretch.section(id: "chorus", name: "Chorus", loop: 60...80)

    @Test func nothingPlayedLeavesTheRunToTheLoopOnNow() {
        // Arrange
        let played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act
        let covered = played.covered(by: .clean)

        // Assert
        #expect(covered == nil)
    }

    @Test func aSectionLoopedThenClearedIsTheSectionsRun() {
        // Arrange: the chorus three times over, then the loop cleared for a
        // few seconds of the bridge
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        for _ in 0..<3 { played.played(from: 60, to: 80, over: Self.chorus) }

        // Act
        played.played(from: 80, to: 85, over: .wholeSong)

        // Assert
        #expect(played.covered(by: .clean) == Self.chorus)
    }

    @Test func thirtySecondsOfTheIntroIsntTheWholeSong() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act
        played.played(from: 0, to: 30, over: .wholeSong)

        // Assert: a passage of the song, as a plain loop's run is
        #expect(played.covered(by: .clean) == .loop(LoopedPassage(seconds: 0...30, leeway: 2)))
    }

    @Test func aMissStoppedPartWayWithNoLoopIsTheWholeSongs() {
        // Arrange: the song from the start, breaking down at 1:10
        var played = PlayedSinceLastRun(songSeconds: 210, leeway: 2)

        // Act
        played.played(from: 0, to: 70, over: .wholeSong)

        // Assert: a miss of the song, not a run over a passage of it; a
        // clean run that short would be the passage's
        #expect(played.covered(by: .miss) == .wholeSong)
        #expect(played.covered(by: .clean) == .loop(LoopedPassage(seconds: 0...70, leeway: 2)))
    }

    @Test func aLoopSavedAsASectionWhilePlayingIsTheSectionsRun() {
        // Arrange: a riff looped for 8 seconds while its name is typed
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 60, to: 64, over: .loop(LoopedPassage(seconds: 60...66, leeway: 2)))
        played.played(from: 62, to: 66, over: .loop(LoopedPassage(seconds: 60...66, leeway: 2)))

        // Act: saved as Riff, then played once
        let riff = PlayedStretch.section(id: "riff", name: "Riff", loop: 60...66)
        played.played(from: 60, to: 66, over: riff)

        // Assert
        #expect(played.covered(by: .clean) == riff)
    }

    @Test func theSongFromStartToEndIsTheWholeSong() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act: in steps, as the player reads its position, missing the
        // last few seconds' fade
        for start in stride(from: 0.0, to: 185, by: 0.5) {
            played.played(from: start, to: start + 0.5, over: .wholeSong)
        }

        // Assert
        #expect(played.covered(by: .clean) == .wholeSong)
    }

    @Test func aCleanRunStoppedAsTheOutroFadesIsTheWholeSongs() {
        // Arrange: a 3:30 song played to its last chord, 25 seconds of fade
        // still to come
        var played = PlayedSinceLastRun(songSeconds: 210, leeway: 2)
        played.played(from: 0, to: 185, over: .wholeSong)

        // Act
        let covered = played.covered(by: .clean)

        // Assert
        #expect(covered == .wholeSong)
    }

    @Test func playingTheSameStretchTwiceCountsItOnce() {
        // Arrange: the first half twice over is still half the song
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 0, to: 100, over: .wholeSong)

        // Act
        played.played(from: 0, to: 100, over: .wholeSong)

        // Assert
        #expect(played.covered(by: .clean) == .loop(LoopedPassage(seconds: 0...100, leeway: 2)))
    }

    @Test func aRunMarkedStartsTheCountAgain() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.played(from: 60, to: 80, over: Self.chorus)

        // Act
        played.startAgain()

        // Assert
        #expect(played.covered(by: .clean) == nil)
    }

    @Test func aRunIsAtTheSlowestTempoPlayed() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act: played at 70, then sped up to 80 before the mark
        played.noteSound(tempoBPM: 70, guitarHeard: false)
        played.noteSound(tempoBPM: 80, guitarHeard: false)

        // Assert
        #expect(played.slowestBPM == 70)
    }

    @Test func aSongWithNoTempoGivesTheRunNone() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act
        played.noteSound(tempoBPM: nil, guitarHeard: false)

        // Assert
        #expect(played.slowestBPM == nil)
    }

    @Test func theGuitarHeardAMomentIsARunWithTheGuitar() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.noteSound(tempoBPM: 80, guitarHeard: false)

        // Act: unmuted for a moment, then muted again before the mark
        played.noteSound(tempoBPM: 80, guitarHeard: true)
        played.noteSound(tempoBPM: 80, guitarHeard: false)

        // Assert
        #expect(played.heardTheGuitar)
    }

    @Test func theGuitarOffThroughoutIsARunWithoutIt() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)

        // Act
        played.noteSound(tempoBPM: 80, guitarHeard: false)
        played.noteSound(tempoBPM: 80, guitarHeard: false)

        // Assert
        #expect(!played.heardTheGuitar)
    }

    @Test func aRunMarkedForgetsTheTempoAndTheGuitar() {
        // Arrange
        var played = PlayedSinceLastRun(songSeconds: 200, leeway: 2)
        played.noteSound(tempoBPM: 70, guitarHeard: true)

        // Act
        played.startAgain()
        played.noteSound(tempoBPM: 80, guitarHeard: false)

        // Assert
        #expect(played.slowestBPM == 80)
        #expect(!played.heardTheGuitar)
    }
}
