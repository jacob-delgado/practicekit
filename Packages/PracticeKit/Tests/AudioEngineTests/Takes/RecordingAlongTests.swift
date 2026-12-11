import AudioEngine
import Testing

/// A take recorded along with the song, which answers one pass of the loop.
struct RecordingAlongTests {
    @Test func aTakeRecordsOnThroughThePassItBeganIn() {
        // Arrange
        let recording = RecordingAlong.take(pass: 1)

        // Act
        let next = recording.afterLoop(played: 1)

        // Assert
        #expect(next == .take(pass: 1))
    }

    @Test(arguments: [RecordingAlong.take(pass: 1), .run(pass: 1)])
    func aTakeEndsAsTheLoopWrapsPastItsPass(_ recording: RecordingAlong) {
        // Act
        let next = recording.afterLoop(played: 2)

        // Assert
        #expect(next == nil)
    }

    @Test(arguments: [
        (RecordingAlong.take(pass: 3), RecordingAlong.take(pass: 0)),
        (.run(pass: 3), .run(pass: 0)),
    ])
    func aTakeBegunAfterTheLoopsLastTimeRecordsItFromItsFirst(
        _ begun: RecordingAlong, _ counted: RecordingAlong
    ) {
        // Arrange: begun as the loop stopped after its 3 times, before
        // Play's seek to its start counts them again
        let recording = begun

        // Act: the seek taken up
        let next = recording.afterLoop(played: 0)

        // Assert: recording on, through the loop's first time
        #expect(next == counted)
    }

    @Test func aTakeCountedAgainEndsAsTheLoopWrapsPastItsFirstTime() {
        // Arrange: begun after the loop's last time, its passes counted again
        let recording = RecordingAlong.take(pass: 3).afterLoop(played: 0)

        // Act
        let next = recording?.afterLoop(played: 1)

        // Assert
        #expect(recording == .take(pass: 0))
        #expect(next == nil)
    }

    @Test(arguments: [RecordingAlong.off, .arming, .armed])
    func nothingRecordedHasNothingToEnd(_ recording: RecordingAlong) {
        // Act
        let next = recording.afterLoop(played: 3)

        // Assert
        #expect(next == recording)
    }
}
