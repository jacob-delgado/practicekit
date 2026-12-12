import Audio
import Foundation
import Testing

/// Sounds played one after another, one sequence at a time.
@MainActor
struct SoundSequenceTests {
    /// What was heard, in order.
    @MainActor
    private final class Heard {
        var sounds: [String] = []

        func steps(_ names: [String]) -> [SoundSequence.Step] {
            SoundSequence.Step.each(of: names, apart: .seconds(1)) { self.sounds.append($0) }
        }
    }

    @Test func aSequencePlaysItsStepsInTurn() async {
        // Arrange
        let heard = Heard()
        let sequence = SoundSequence(sleep: { _ in })

        // Act
        sequence.play(heard.steps(["C", "E", "G"]))
        await sequence.played()

        // Assert
        #expect(heard.sounds == ["C", "E", "G"])
    }

    @Test func aNewSequenceEndsTheOnePlaying() async {
        // Arrange
        let heard = Heard()
        let sequence = SoundSequence(sleep: { _ in await Task.yield() })

        // Act
        sequence.play(heard.steps(["C", "E", "G"]))
        sequence.play(heard.steps(["A", "B"]))
        await sequence.played()

        // Assert: never the first's after the second began
        #expect(heard.sounds == ["A", "B"])
    }

    @Test func stopEndsTheSequence() async throws {
        // Arrange
        let heard = Heard()
        let sequence = SoundSequence(sleep: { _ in await Task.yield() })
        sequence.play(heard.steps(["C", "E", "G"]))

        // Act
        sequence.stop()
        // Time for a sequence that went on to be heard.
        try await Task.sleep(for: .milliseconds(50))

        // Assert
        #expect(heard.sounds.isEmpty)
    }

    /// Answering a card while its melody plays: the note sounding rings
    /// out, and none after it plays.
    @Test func stopAfterASoundEndsTheRest() async throws {
        // Arrange: C heard, E and G waiting their turn
        let heard = Heard()
        let sequence = SoundSequence(sleep: { _ in try await Task.sleep(for: .milliseconds(100)) })
        sequence.play(heard.steps(["C", "E", "G"]))
        while heard.sounds.isEmpty { await Task.yield() }

        // Act
        sequence.stop()
        // Time for the rest to be heard, were they still to play.
        try await Task.sleep(for: .milliseconds(400))

        // Assert
        #expect(heard.sounds == ["C"])
    }
}
