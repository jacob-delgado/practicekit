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
}
