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

    @Test(arguments: [RecordingAlong.off, .arming, .armed])
    func nothingRecordedHasNothingToEnd(_ recording: RecordingAlong) {
        // Act
        let next = recording.afterLoop(played: 3)

        // Assert
        #expect(next == recording)
    }
}
