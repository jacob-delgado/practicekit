import AudioEngine
import Testing

struct TransportTests {
    @Test func advancingReadsTheNextFramesAndMovesThePosition() throws {
        // Arrange
        var transport = try Transport(length: 1_000)

        // Act
        let reads = transport.advance(by: 100)

        // Assert
        #expect(reads == [0..<100])
        #expect(transport.position == 100)
    }

    @Test func atTheEndPlaybackStopsWithoutReadingPastIt() throws {
        // Arrange
        var transport = try Transport(length: 1_000)
        try transport.seek(to: 950)

        // Act
        let reads = transport.advance(by: 100)

        // Assert
        #expect(reads == [950..<1_000])
        #expect(transport.position == 1_000)
        #expect(transport.isAtEnd)
    }

    @Test func aLoopToldToStopAfterItsPassesReadsNoFurther() throws {
        // Arrange: a loop to play twice
        var transport = try Transport(length: 1_000)
        try transport.setLoop(200..<300)
        try transport.seek(to: 200)
        transport.stopAfterPasses = 2

        // Act
        let reads = transport.advance(by: 500)

        // Assert: two passes, then nothing, though the song goes on
        #expect(reads == [200..<300, 200..<300])
        #expect(transport.isFinished)
        #expect(!transport.isAtEnd)
    }

    @Test func moreFinishedPassesLetTheLoopPlayOn() throws {
        // Arrange: a loop that played its one pass
        var transport = try Transport(length: 1_000)
        try transport.setLoop(200..<300)
        try transport.seek(to: 200)
        transport.stopAfterPasses = 1
        _ = transport.advance(by: 500)

        // Act
        transport.stopAfterPasses = 2
        let reads = transport.advance(by: 500)

        // Assert: from the loop's start, once more
        #expect(reads == [200..<300])
    }

    @Test func aSeekAfterTheLoopsPassesPlaysThemAgain() throws {
        // Arrange: a loop that played its one pass
        var transport = try Transport(length: 1_000)
        try transport.setLoop(200..<300)
        try transport.seek(to: 200)
        transport.stopAfterPasses = 1
        _ = transport.advance(by: 500)

        // Act: back to the loop's start, as Play does
        try transport.seek(to: 200)
        let reads = transport.advance(by: 500)

        // Assert: its pass again, counted from the first
        #expect(reads == [200..<300])
        #expect(transport.completedLoopPasses == 1)
    }

    @Test func aStopAfterBelowThePassesPlayedCountsThemAgain() throws {
        // Arrange: a loop played six times and a half, with no limit
        var transport = try Transport(length: 1_000)
        try transport.setLoop(200..<300)
        try transport.seek(to: 200)
        _ = transport.advance(by: 650)

        // Act: Stop after 5 chosen, then Play
        transport.stopAfterPasses = 5
        let reads = transport.advance(by: 1_000)

        // Assert: the half pass, then 4 more, from the first time
        #expect(reads.first == 250..<300)
        #expect(reads.count == 5)
        #expect(transport.completedLoopPasses == 5)
    }

    @Test func aStopAfterAboveThePassesPlayedKeepsCountingThem() throws {
        // Arrange: a loop played twice and a half
        var transport = try Transport(length: 1_000)
        try transport.setLoop(200..<300)
        try transport.seek(to: 200)
        _ = transport.advance(by: 250)

        // Act
        transport.stopAfterPasses = 3
        let reads = transport.advance(by: 1_000)

        // Assert: the third time's half, then done
        #expect(reads == [250..<300])
        #expect(transport.completedLoopPasses == 3)
    }

    @Test func aSeekDuringTheLoopsPassesKeepsCountingThem() throws {
        // Arrange: a loop to play twice, one pass played
        var transport = try Transport(length: 1_000)
        try transport.setLoop(200..<300)
        try transport.seek(to: 200)
        transport.stopAfterPasses = 2
        _ = transport.advance(by: 150)

        // Act: back to its start, part way through the second pass
        try transport.seek(to: 200)
        let reads = transport.advance(by: 500)

        // Assert: the second pass, then done
        #expect(reads == [200..<300])
        #expect(transport.completedLoopPasses == 2)
    }

    @Test func aLoopWrapsBackToItsStartAndCountsThePass() throws {
        // Arrange
        var transport = try Transport(length: 1_000)
        try transport.setLoop(200..<300)
        try transport.seek(to: 280)

        // Act
        let reads = transport.advance(by: 50)

        // Assert
        #expect(reads == [280..<300, 200..<230])
        #expect(transport.position == 230)
        #expect(transport.completedLoopPasses == 1)
    }

    @Test func aBlockLongerThanTheLoopWrapsMoreThanOnce() throws {
        // Arrange
        var transport = try Transport(length: 1_000)
        try transport.setLoop(0..<10)

        // Act
        let reads = transport.advance(by: 25)

        // Assert
        #expect(reads == [0..<10, 0..<10, 0..<5])
        #expect(transport.completedLoopPasses == 2)
    }

    @Test func settingALoopOutsideTheSongIsRefused() throws {
        // Arrange
        var transport = try Transport(length: 1_000)

        // Act & Assert
        #expect(throws: Transport.Failure.loopOutsideSong) {
            try transport.setLoop(900..<1_100)
        }
    }

    @Test func seekingBeforeALoopLeavesItUntilPlaybackReachesIt() throws {
        // Arrange
        var transport = try Transport(length: 1_000)
        try transport.setLoop(500..<600)
        try transport.seek(to: 450)

        // Act
        let reads = transport.advance(by: 100)

        // Assert: plays into the loop, then wraps at its end
        #expect(reads == [450..<550])
        #expect(transport.completedLoopPasses == 0)
    }

    @Test func clearingTheLoopPlaysOnPastItsEnd() throws {
        // Arrange
        var transport = try Transport(length: 1_000)
        try transport.setLoop(0..<100)
        try transport.seek(to: 90)
        transport.clearLoop()

        // Act
        let reads = transport.advance(by: 20)

        // Assert
        #expect(reads == [90..<110])
    }

    @Test func anEmptySongIsRefused() {
        // Act & Assert
        #expect(throws: Transport.Failure.emptySong) { try Transport(length: 0) }
    }

    @Test func aRestBetweenRepeatsComesAfterEachPass() throws {
        // Arrange: loop 10..<20 with a 5-frame rest, at frame 10
        var transport = try Transport(length: 100)
        try transport.setLoop(10..<20)
        transport.restBetweenPasses = 5
        try transport.seek(to: 10)
        var reads: [Range<Int>] = []
        var rests: [Int] = []

        // Act: a block of 32 frames: 10 played, 5 rest, 10 played, 5 rest, 2
        transport.advance(by: 32, read: { reads.append($0) }, rest: { rests.append($0) })

        // Assert
        #expect(reads == [10..<20, 10..<20, 10..<12])
        #expect(rests == [5, 5])
        #expect(transport.completedLoopPasses == 2)
    }

    @Test func aRestSplitAcrossBlocksResumesWhereItLeftOff() throws {
        // Arrange: loop 0..<4 with a 6-frame rest
        var transport = try Transport(length: 10)
        try transport.setLoop(0..<4)
        transport.restBetweenPasses = 6
        var rests: [Int] = []

        // Act: 7 frames (4 played, 3 rest), then 5 (3 rest, 2 played)
        transport.advance(by: 7, read: { _ in }, rest: { rests.append($0) })
        let reads = transport.advance(by: 5)

        // Assert: the rest finishes before the loop plays on
        #expect(rests == [3])
        #expect(reads == [0..<2])
    }

    @Test func withoutARestTheLoopWrapsStraightBack() throws {
        // Arrange
        var transport = try Transport(length: 100)
        try transport.setLoop(0..<10)

        // Act
        let reads = transport.advance(by: 15)

        // Assert
        #expect(reads == [0..<10, 0..<5])
    }
}
