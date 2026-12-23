import AudioEngine
import Testing

/// What the looper says as it moves on, for someone following it by ear:
/// that it began recording, and each layer it finished, once.
struct LooperNewsTests {
    @Test func recordingBeginningIsSaid() {
        // Arrange
        let armed = LooperReading(phase: .armed, layers: 1)

        // Act
        let news = LooperNews(from: armed, to: LooperReading(phase: .recording, layers: 1))

        // Assert
        #expect(news == .recording)
    }

    @Test(arguments: [LoopTrack.Phase.looping, .armed])
    func aLayerFinishingIsSaidWithHowManyLoop(next phase: LoopTrack.Phase) {
        // Arrange: an overdub recording, then finished, or another armed
        // at once
        let recording = LooperReading(phase: .recording, layers: 1)

        // Act
        let news = LooperNews(from: recording, to: LooperReading(phase: phase, layers: 2))

        // Assert
        #expect(news == .looping(layers: 2))
    }

    @Test func aLayerFinishedBetweenReadingsThatMissedItsRecordingIsSaid() {
        // Arrange
        let armed = LooperReading(phase: .armed, layers: 0)

        // Act
        let news = LooperNews(from: armed, to: LooperReading(phase: .looping, layers: 1))

        // Assert
        #expect(news == .looping(layers: 1))
    }

    @Test(arguments: [
        (LooperReading(phase: .recording, layers: 1), LooperReading(phase: .recording, layers: 1)),
        (LooperReading(phase: .looping, layers: 2), LooperReading(phase: .looping, layers: 2)),
        (LooperReading(phase: .looping, layers: 2), LooperReading(phase: .looping, layers: 1)),
        (LooperReading(phase: .looping, layers: 2), LooperReading(phase: .empty, layers: 0)),
        (LooperReading(phase: .recording, layers: 1), LooperReading(phase: .looping, layers: 1)),
        (LooperReading(phase: .looping, layers: 1), LooperReading(phase: .armed, layers: 1)),
    ])
    func nothingElseIsNews(before: LooperReading, after: LooperReading) {
        // Act: the same again, Undo, Clear, a layer left out, Overdub
        // pressed
        let news = LooperNews(from: before, to: after)

        // Assert: the person did it, or the pause says it
        #expect(news == nil)
    }
}
