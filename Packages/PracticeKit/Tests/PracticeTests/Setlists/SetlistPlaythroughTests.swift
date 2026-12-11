import Practice
import Testing
import Theory

struct SetlistPlaythroughTests {
    private static let dropD = GuitarSetup(tuning: .dropD)
    private static let standard = GuitarSetup()

    /// Standard, then Drop D, then a song whose guitar isn't known.
    private static let setlist: [GuitarSetup?] = [standard, dropD, nil]

    @Test func eachChangeIsFromTheGuitarTheSongBeforeLeftAndAnUnknownOneAsksNone() {
        // Act
        let changes = SetlistPlaythrough.changes(along: [Self.dropD, nil, Self.standard, nil])

        // Assert: from standard to Drop D, nothing, back, nothing
        #expect(changes == ["Retune to Drop D", nil, "Retune to Standard", nil])
    }

    @Test func aFirstSongThatNeedsTheGuitarChangedWaitsForPlay() {
        // Act
        var run = SetlistPlaythrough(guitars: [Self.dropD, Self.standard])

        // Assert: it waits on the first song, which then starts
        #expect(run.phase == .waitingToChange("Retune to Drop D"))
        #expect(run.next == 0)
        run.playNextNow()
        #expect(run.phase == .playing)
        #expect(run.index == 0)
        #expect(run.starts == 1)
    }

    @Test func aSongEndedCountsDownToTheNextOrWaitsForAChange() {
        // Arrange
        var run = SetlistPlaythrough(guitars: Self.setlist)

        // Act: the first song ends
        run.songEnded()

        // Assert: Drop D next, so it waits
        #expect(run.phase == .waitingToChange("Retune to Drop D"))
        run.playNextNow()
        run.songEnded()
        #expect(run.phase == .countingDown(SetlistPlaythrough.pause))
    }

    @Test func theCountdownTicksToTheNextSong() {
        // Arrange: Standard, then Standard: no change
        var run = SetlistPlaythrough(guitars: [Self.standard, Self.standard])
        run.songEnded()

        // Act
        for _ in 0..<SetlistPlaythrough.pause { run.tick() }

        // Assert
        #expect(run.phase == .playing)
        #expect(run.index == 1)
        #expect(run.starts == 1)
    }

    @Test func nextSongMidSongWaitsForAChangeTheNextNeeds() {
        // Arrange
        var run = SetlistPlaythrough(guitars: Self.setlist)

        // Act
        run.playNext()

        // Assert: not straight into Drop D
        #expect(run.phase == .waitingToChange("Retune to Drop D"))
        #expect(run.index == 0)
    }

    @Test func playAgainChangesFromTheLastSongsGuitar() {
        // Arrange: played through, ending in Drop D
        var run = SetlistPlaythrough(guitars: [Self.standard, Self.dropD])
        run.songEnded()
        run.playNextNow()
        run.songEnded()
        #expect(run.phase == .finished)

        // Act
        run.playAgain()

        // Assert: back to standard before the first
        #expect(run.phase == .waitingToChange("Retune to Standard"))
        #expect(run.next == 0)
    }

    @Test func aStoppedRunMovesOnNoMore() {
        // Arrange
        var run = SetlistPlaythrough(guitars: [Self.standard, Self.standard])
        run.songEnded()

        // Act: stopped, then a late tick and the song's end
        run.stop()
        run.tick()
        run.songEnded()
        run.playNextNow()

        // Assert
        #expect(run.phase == .ended)
        #expect(run.index == 0)
    }

    @Test func eachSongsGuitarIsTheOneItAskedForOrTheOneBefore() {
        // Arrange
        var run = SetlistPlaythrough(guitars: Self.setlist)
        run.songEnded()
        run.playNextNow()
        run.songEnded()

        // Act: on to the song whose guitar isn't known
        for _ in 0..<SetlistPlaythrough.pause { run.tick() }

        // Assert: still Drop D
        #expect(run.index == 2)
        #expect(run.guitar == Self.dropD)
    }
}
