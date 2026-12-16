import Foundation
import Journal
import Testing

/// The steps Progress counts as early, on time or over: those paced as
/// their sessions ended.
@MainActor
struct PacedStepsTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func eachEndedStepKeepsItsPlannedAndActualSeconds() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.tune, 2), (.song, 3)], at: Self.noon)

        // Act: tuning took 2:05, the song 2:40; ended twice, kept once
        for _ in 0..<2 {
            try journal.end(
                session, as: .finished, at: Self.noon + 285, pausedSeconds: 0,
                stepSeconds: [125, 160])
        }

        // Assert
        let paced = try journal.pacedSteps(of: sam).sorted { $0.order < $1.order }
        #expect(paced.map(\.kind) == [.tune, .song])
        #expect(paced.map(\.plannedSeconds) == [120, 180])
        #expect(paced.map(\.actualSeconds) == [125, 160])
    }

    @Test func onlyThePersonsPacedStepsCount() throws {
        // Arrange: Sam's session running, Alex's ended
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        _ = try journal.startSession(for: sam, song: nil, steps: [(.tune, 2)], at: Self.noon)
        let alexs = try journal.startSession(
            for: alex, song: nil, steps: [(.tune, 2)], at: Self.noon)

        // Act
        try journal.end(
            alexs, as: .finished, at: Self.noon + 100, pausedSeconds: 0, stepSeconds: [100])

        // Assert
        #expect(try journal.pacedSteps(of: sam).isEmpty)
        #expect(try journal.pacedSteps(of: alex).count == 1)
    }
}
