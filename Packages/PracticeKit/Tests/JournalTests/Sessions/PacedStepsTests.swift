import Foundation
import Journal
import Testing

/// The steps Progress counts as early, on time or over: those paced as
/// their sessions ended, copied from each session the long read hands
/// over.
@MainActor
struct PacedStepsTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func eachEndedStepKeepsItsPlannedAndActualSeconds() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.warmUp, 2), (.song, 3)], at: Self.noon)

        // Act: the warm-up took 2:05, the song 2:40
        try journal.end(
            session, as: .finished, at: Self.noon + 285,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [125, 160]))

        // Assert
        #expect(
            session.pacedSteps == [
                PacedStep(kind: .warmUp, plannedSeconds: 120, actualSeconds: 125),
                PacedStep(kind: .song, plannedSeconds: 180, actualSeconds: 160),
            ])
    }

    @Test func aStepIsPacedOnceItsSessionEndsWithItsTime() throws {
        // Arrange: a warm-up and a song; the song cut short
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.warmUp, 2), (.song, 3)], at: Self.noon)
        let running = session.pacedSteps

        // Act
        try journal.end(
            session, as: .finished, at: Self.noon + 100,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [100, nil]))

        // Assert: none while it ran; then the warm-up alone
        #expect(running.isEmpty)
        #expect(session.pacedSteps.map(\.kind) == [.warmUp])
    }

    @Test func tuningIsntPacedHoweverLongItTook() throws {
        // Arrange: tuning, planned for none of the session's minutes
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.tune, 2), (.song, 3)], at: Self.noon)

        // Act: kept with a time, tuning took 2:05
        try journal.end(
            session, as: .finished, at: Self.noon + 285,
            measured: .init(pausedSeconds: 0, tuningSeconds: 125, stepSeconds: [125, 160]))

        // Assert: the song alone, as tuning has no minutes to be over
        #expect(session.pacedSteps.map(\.kind) == [.song])
    }
}
