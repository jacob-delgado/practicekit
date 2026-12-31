import Audio
import Foundation
import Synchronization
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

    @Test func stopEndsTheSequence() async {
        // Arrange
        let heard = Heard()
        let sequence = SoundSequence(sleep: { _ in await Task.yield() })
        sequence.play(heard.steps(["C", "E", "G"]))

        // Act
        sequence.stop()
        await sequence.played()

        // Assert
        #expect(heard.sounds.isEmpty)
    }

    /// A clock a test moves: by what a sleep waits, and by what a sound
    /// takes to make before it plays.
    private final class TestClock: Sendable {
        private let start = ContinuousClock.now
        private let elapsed = Mutex(Duration.zero)

        var now: ContinuousClock.Instant { start + elapsed.withLock { $0 } }
        var sinceStart: Duration { elapsed.withLock { $0 } }

        func advance(by duration: Duration) { elapsed.withLock { $0 += duration } }
    }

    /// A melody's notes come on its beat however long each takes to make
    /// (Learn's plucks are built as they play): a note late by what the
    /// one before took held every later note back as well.
    @Test func eachStepPlaysOnTimeHoweverLongTheLastTookToMake() async {
        // Arrange: each sound 300 ms in the making, a second apart
        let clock = TestClock()
        let sequence = SoundSequence(
            now: { clock.now }, sleep: { clock.advance(by: $0) })
        var heardAt: [Duration] = []
        let steps = SoundSequence.Step.each(of: [0, 1, 2], apart: .seconds(1)) { _ in
            heardAt.append(clock.sinceStart)
            clock.advance(by: .milliseconds(300))
        }

        // Act
        sequence.play(steps)
        await sequence.played()

        // Assert
        #expect(heardAt == [.zero, .seconds(1), .seconds(2)])
    }

    /// A step found due already, after the main actor stalled, plays at
    /// once, and the steps after it keep their spacing from it: played
    /// in the same turn, the tone, which takes only the latest sound
    /// handed it between blocks, would sound only the last.
    @Test func stepsAfterAStallKeepTheirSpacing() async {
        // Arrange: the first sound held up 2.5 s, past two steps' turns
        let clock = TestClock()
        let sequence = SoundSequence(
            now: { clock.now }, sleep: { clock.advance(by: $0) })
        var heardAt: [Duration] = []
        let steps = SoundSequence.Step.each(of: [0, 1, 2, 3], apart: .seconds(1)) { step in
            heardAt.append(clock.sinceStart)
            if step == 0 { clock.advance(by: .milliseconds(2_500)) }
        }

        // Act
        sequence.play(steps)
        await sequence.played()

        // Assert
        #expect(
            heardAt == [.zero, .milliseconds(2_500), .milliseconds(3_500), .milliseconds(4_500)])
    }

    /// Answering a card while its melody plays: the note sounding rings
    /// out, and none after it plays. A Stop that missed the wait would
    /// hold the test an hour: the time limit says so sooner.
    @Test(.timeLimit(.minutes(1))) func stopAfterASoundEndsTheRest() async {
        // Arrange: C heard, E and G waiting their turn, a wait only Stop
        // ends
        let heard = Heard()
        let sequence = SoundSequence(sleep: { _ in try await Task.sleep(for: .seconds(3_600)) })
        sequence.play(heard.steps(["C", "E", "G"]))
        while heard.sounds.isEmpty { await Task.yield() }

        // Act
        sequence.stop()
        await sequence.played()

        // Assert
        #expect(heard.sounds == ["C"])
    }

    /// Stop while a step's wait goes on regardless, as a clock that
    /// can't be cancelled would: the steps after it never play.
    @Test func stopDuringAWaitThatGoesOnEndsTheRest() async {
        // Arrange: C heard, E's wait under way
        let heard = Heard()
        let sequence = SoundSequence(sleep: { _ in
            for _ in 0..<10 { await Task.yield() }
        })
        sequence.play(heard.steps(["C", "E", "G"]))
        while heard.sounds.isEmpty { await Task.yield() }

        // Act
        sequence.stop()
        await sequence.played()

        // Assert
        #expect(heard.sounds == ["C"])
    }
}
