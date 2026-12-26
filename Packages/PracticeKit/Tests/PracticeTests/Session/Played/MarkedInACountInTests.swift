import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// A Clean or Miss pressed while what the step's run is played to counts
/// in, before any of the run can have been played, records nothing: a
/// pedal pressed early marks no run. The press is dropped, not kept; the
/// count-in goes on, and one pressed once the song, or the click, has
/// come in marks the run.
struct MarkedInACountInTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)
    private static let bridge = SongFocus.Part(id: .bridge, name: "Bridge", seconds: 40...60)
    /// A review's run through the whole song, its bridge marked.
    private static let runThrough = RunThrough.Played(.song(parts: [bridge]), atFullSpeed: 92)

    /// A run a count-in meets, each awaited on a step of its own.
    enum AwaitedRun: CaseIterable, Sendable {
        /// The song step's cold run, counted in by Play or Record.
        case coldRun
        /// A review's run through its song.
        case runThrough
        /// A review's run once more, after the part it slipped in held.
        case onceMore
        /// A drill's rep, counted in by the click.
        case drillRep

        /// What the run is, recorded.
        var recorded: RepCoach.Recorded.Run {
            switch self {
            case .coldRun: .coldRun
            case .runThrough: .runThrough
            case .onceMore: .onceMore
            case .drillRep: .rep
            }
        }

        /// A session awaiting the run, on the step that takes it.
        func session() throws -> SessionRun {
            switch self {
            case .coldRun: return try Self.session(of: .song(.whole(songA)))
            case .runThrough: return try Self.session(of: .review)
            case .drillRep: return try Self.session(of: .drill(.warmUp))
            case .onceMore:
                // Stopped in the bridge, which then held.
                var run = try Self.session(of: .review)
                try run.record(
                    .miss, runningThrough: MarkedInACountInTests.runThrough, countIn: .notUnderWay)
                try run.answerRunThrough(.stopped)
                try run.runThroughSlipped(in: MarkedInACountInTests.bridge)
                for _ in 1...3 { try run.record(.clean, countIn: .notUnderWay) }
                return run
            }
        }

        private static func session(of step: PracticeStep) throws -> SessionRun {
            SessionRun(
                plan: try PlanDraft(suggested: [PlannedStep(step, minutes: 5)]).approve(),
                at: MarkedInACountInTests.start)
        }
    }

    @Test(arguments: AwaitedRun.allCases)
    func aMarkInTheCountInRecordsNothingAndTheRunIsMarkedAfter(_ awaited: AwaitedRun) throws {
        // Arrange
        var run = try awaited.session()
        let before = run

        // Act & Assert: Clean in the count-in, refused
        #expect(throws: SessionRun.Failure.countingIn) {
            try run.record(.clean, runningThrough: Self.runThrough, countIn: .underWay)
        }

        // Assert: nothing recorded, and no rep taken while it counts in
        #expect(run == before)
        #expect(!run.canRecordRep(countIn: .underWay))
        #expect(run.canRecordRep(countIn: .notUnderWay))

        // Act: the song, or the click, come in
        let recorded = try run.record(
            .clean, runningThrough: Self.runThrough, countIn: .notUnderWay)

        // Assert: the run it awaited
        #expect(recorded.run == awaited.recorded)
    }
}
