import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// A session's longest run of clean reps in a row, and the tempo it held,
/// for its summary: as Progress charts runs, back to back over the same of
/// the song, and only over what passes the step.
@MainActor
struct CleanRunTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)

    /// A rep: clean or missed, the cold run or not, at a tempo, over what
    /// of the song.
    private struct Played {
        var isClean = true
        var isColdRun = false
        let bpm: Int?
        var covering = RepCoverage.wholeSong
    }

    /// A session on Song A in `journal` whose steps of `kinds` hold
    /// `reps`, step by step.
    private static func session(
        in journal: Journal, _ kinds: [MethodStep], reps: [[Played]]
    ) throws -> PracticeSession {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: kinds.map { ($0, 10) },
            at: monday)
        var time = monday
        for (step, played) in zip(session.orderedSteps, reps) {
            for rep in played {
                time += 60
                try journal.recordRep(
                    clean: rep.isClean, coldRun: rep.isColdRun,
                    tempo: .played(atBPM: rep.bpm, in: step),
                    covering: rep.covering, in: step, at: time)
            }
        }
        return session
    }

    @Test func theLongestRunHoldsItsSlowestRepsTempo() throws {
        // Arrange: the cold run at 100, two clean, a miss, then three clean
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(
            in: journal, [.song],
            reps: [
                [
                    Played(isColdRun: true, bpm: 100), Played(bpm: 80), Played(bpm: 84),
                    Played(isClean: false, bpm: 84), Played(bpm: 90), Played(bpm: 86),
                    Played(bpm: 90),
                ]
            ])

        // Act
        let run = journal.longestCleanRun(in: session, passingAt: 5)

        // Assert: the cold run not one of them
        #expect(run == CleanRun(count: 3, heldBPM: 86, stepIndex: 0))
    }

    @Test func aRunDoesntCarryFromOneStepToTheNext() throws {
        // Arrange: two clean ending the song step at 70, two more starting
        // the scale at 90
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(
            in: journal, [.song, .scale],
            reps: [[Played(bpm: 70), Played(bpm: 70)], [Played(bpm: 90), Played(bpm: 90)]])

        // Act
        let run = journal.longestCleanRun(in: session, passingAt: 5)

        // Assert: two, the faster on a tie, the scale step's
        #expect(run == CleanRun(count: 2, heldBPM: 90, stepIndex: 1))
    }

    @Test func aLoopBetweenWholeRunsEndsTheirRunAndIsNoneItself() throws {
        // Arrange: two whole runs, three over a plain loop, two whole again
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(
            in: journal, [.song],
            reps: [
                [Played(bpm: 80), Played(bpm: 80)]
                    + Array(repeating: Played(bpm: 90, covering: .loop), count: 3)
                    + [Played(bpm: 84), Played(bpm: 84)]
            ])

        // Act
        let run = journal.longestCleanRun(in: session, passingAt: 5)

        // Assert: as Progress charts it, not five in a row, nor the loop's
        #expect(run == CleanRun(count: 2, heldBPM: 84, stepIndex: 0))
    }

    @Test func aSectionsRunInAWholeSongStepIsNoneOfItsRuns() throws {
        // Arrange: two whole runs, then five clean on the chorus, which a
        // step on the whole song can't pass on
        let journal = try Journal.inMemory(knowing: songA)
        let chorus = RepCoverage.section(
            id: try journal.section("Chorus", of: songA), name: "Chorus")
        let session = try Self.session(
            in: journal, [.song],
            reps: [
                [Played(bpm: 80), Played(bpm: 80)]
                    + Array(repeating: Played(bpm: 72, covering: chorus), count: 5)
            ])

        // Act
        let run = journal.longestCleanRun(in: session, passingAt: 5)

        // Assert: the step's own two, not the chorus's five
        #expect(run == CleanRun(count: 2, heldBPM: 80, stepIndex: 0))
    }

    @Test func aRunWithARepWithoutATempoHoldsNone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(
            in: journal, [.song], reps: [[Played(bpm: 80), Played(bpm: nil)]])

        // Act
        let run = journal.longestCleanRun(in: session, passingAt: 5)

        // Assert
        #expect(run == CleanRun(count: 2, heldBPM: nil, stepIndex: 0))
    }

    @Test func aRunPastFiveHoldsItsFastestFiveInARowAsProgressDoes() throws {
        // Arrange: five clean at 60, then, sped up, five at 70, no miss
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(
            in: journal, [.song],
            reps: [
                Array(repeating: Played(bpm: 60), count: 5)
                    + Array(repeating: Played(bpm: 70), count: 5)
            ])

        // Act
        let run = journal.longestCleanRun(in: session, passingAt: 5)

        // Assert: all ten, and the five at 70 Progress charts, not the 60
        // the first of them were played at
        #expect(run == CleanRun(count: 10, heldBPM: 70, stepIndex: 0))
    }

    @Test func fiveInARowAcrossARepWithoutATempoHoldNone() throws {
        // Arrange: six clean, the third without a tempo
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(
            in: journal, [.song],
            reps: [
                [Played(bpm: 80), Played(bpm: 80), Played(bpm: nil)]
                    + Array(repeating: Played(bpm: 80), count: 3)
            ])

        // Act
        let run = journal.longestCleanRun(in: session, passingAt: 5)

        // Assert: six clean, but no five with a tempo each, as Progress
        // restarts its count there
        #expect(run == CleanRun(count: 6, heldBPM: nil, stepIndex: 0))
    }

    @Test func aSessionWithoutACleanWarmRepHasNoRun() throws {
        // Arrange: a clean cold run, then a miss
        let journal = try Journal.inMemory(knowing: songA)
        let session = try Self.session(
            in: journal, [.song],
            reps: [[Played(isColdRun: true, bpm: 80), Played(isClean: false, bpm: 80)]])

        // Act
        let run = journal.longestCleanRun(in: session, passingAt: 5)

        // Assert
        #expect(run == nil)
    }
}
