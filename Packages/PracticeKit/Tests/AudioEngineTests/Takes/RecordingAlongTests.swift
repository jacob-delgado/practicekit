import AudioEngine
import Testing

/// A take recorded along with the song, which answers one pass of the loop.
struct RecordingAlongTests {
    @Test(arguments: [
        (PracticeRenderer.Halt?.none, RecordingAlong.Pass.playing(2)),
        (.endOfSong, .playing(2)),
        (.passesDone, .firstAgain(after: 2)),
    ])
    func aTakeBegunAfterTheLoopsTimesAnswersItsFirstTimeAgain(
        halt: PracticeRenderer.Halt?, pass: RecordingAlong.Pass
    ) {
        // Act
        let begun = RecordingAlong.Pass(begunAfter: 2, halt: halt)

        // Assert
        #expect(begun == pass)
    }

    @Test func aTakeRecordsOnThroughThePassItBeganIn() {
        // Arrange
        let recording = RecordingAlong.take(.playing(1))

        // Act
        let next = recording.afterLoop(played: 1)

        // Assert
        #expect(next == .take(.playing(1)))
    }

    @Test(arguments: [RecordingAlong.take(.playing(1)), .run(.playing(1))])
    func aTakeEndsAsTheLoopWrapsPastItsPass(_ recording: RecordingAlong) {
        // Act
        let next = recording.afterLoop(played: 2)

        // Assert
        #expect(next == nil)
    }

    /// ] in the loop's second time: the loop set again counts its passes
    /// from none, and the song jumps back to its start.
    @Test(arguments: [RecordingAlong.take(.playing(1)), .run(.playing(1))])
    func aTakeEndsAsItsPassesAreCountedAgainByASeekItDidNotStart(
        _ recording: RecordingAlong
    ) {
        // Act
        let next = recording.afterLoop(played: 0)

        // Assert
        #expect(next == nil)
    }

    @Test(arguments: [RecordingAlong.take(.playing(1)), .run(.firstAgain(after: 3))])
    func aTakeEndsAtASeekItDidNotStart(_ recording: RecordingAlong) {
        // Act
        let next = recording.afterSeek

        // Assert
        #expect(next == nil)
    }

    @Test(arguments: [RecordingAlong.waiting(.off), .waiting(.arming), .waiting(.armed)])
    func nothingRecordedWaitsOnThroughASeek(_ recording: RecordingAlong) {
        // Act
        let next = recording.afterSeek

        // Assert
        #expect(next == recording)
    }

    @Test(arguments: [
        (RecordingAlong.take(.firstAgain(after: 3)), RecordingAlong.take(.playing(0))),
        (.run(.firstAgain(after: 3)), .run(.playing(0))),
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

    @Test func aTakeBegunAfterTheLoopsLastTimeWaitsForPlaysSeek() {
        // Arrange
        let recording = RecordingAlong.take(.firstAgain(after: 3))

        // Act: the seek not yet taken up
        let next = recording.afterLoop(played: 3)

        // Assert
        #expect(next == recording)
    }

    @Test func aTakeCountedAgainEndsAsTheLoopWrapsPastItsFirstTime() {
        // Arrange: begun after the loop's last time, its passes counted again
        let recording = RecordingAlong.take(.firstAgain(after: 3)).afterLoop(played: 0)

        // Act
        let next = recording?.afterLoop(played: 1)

        // Assert
        #expect(recording == .take(.playing(0)))
        #expect(next == nil)
    }

    @Test(arguments: [RecordingAlong.waiting(.off), .waiting(.arming), .waiting(.armed)])
    func nothingRecordedHasNothingToEnd(_ recording: RecordingAlong) {
        // Act
        let next = recording.afterLoop(played: 3)

        // Assert
        #expect(next == recording)
    }
}
