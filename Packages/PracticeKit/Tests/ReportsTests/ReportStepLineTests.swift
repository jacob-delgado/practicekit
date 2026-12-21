import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// What a report says of a step and its session, for a teacher to judge
/// readiness by.
@MainActor
struct ReportStepLineTests {
    private typealias Rep = PracticeReport.Rep

    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)

    /// A report on one session of Song A whose song step had `reps`, the
    /// song's full speed 100 BPM.
    private static func report(ofReps reps: [Rep]) throws -> PracticeReport {
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: monday)
        let step = try #require(session.orderedSteps.first)
        for (offset, rep) in reps.enumerated() {
            try journal.recordRep(
                clean: rep.isClean, coldRun: rep.isColdRun, tempo: .song(atBPM: rep.tempoBPM),
                in: step,
                at: monday + Double(offset + 1) * 20)
        }
        try journal.finish(session, at: monday + 600, pausedSeconds: 0)
        return try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: monday, duration: 86_400))
    }

    private static func clean(at tempo: Int?) -> Rep {
        Rep(isClean: true, isColdRun: false, tempoBPM: tempo)
    }

    private static func missed(at tempo: Int?) -> Rep {
        Rep(isClean: false, isColdRun: false, tempoBPM: tempo)
    }

    @Test func aStepSaysTheColdRunThenEachRepInTheOrderPlayedThenItsResult() throws {
        // Arrange
        let report = try Self.report(ofReps: [
            Rep(isClean: true, isColdRun: true, tempoBPM: 60), Self.clean(at: 61),
            Self.clean(at: 63), Self.missed(at: 67), Self.clean(at: 65), Self.clean(at: 65),
        ])

        // Act
        let line = report.sessions.first?.steps.first?.line(cleanInARow: 5)

        // Assert
        #expect(
            line
                == "Cold run clean at 60 BPM · clean at 61, 63 BPM · miss at 67 BPM"
                + " · clean at 65, 65 BPM · best 2 in a row at 65")
    }

    @Test func aStepThatHeldATempoEndsWithIt() throws {
        // Arrange: two clean, a miss, then five clean from 64 up
        let report = try Self.report(
            ofReps: [Self.clean(at: 61), Self.clean(at: 62), Self.missed(at: 63)]
                + [64, 65, 65, 65, 65].map { Self.clean(at: $0) })

        // Act
        let line = report.sessions.first?.steps.first?.line(cleanInARow: 5)

        // Assert: in the order played, a run of one tempo as one, then the
        // five in a row held at the slowest of them
        #expect(
            line
                == "Clean at 61, 62 BPM · miss at 63 BPM · clean at 64, 65 ×4 BPM"
                + " · held 5 in a row at 64")
    }

    @Test func aReviewSaysItsRunThroughThenTheRepsAfter() throws {
        // Arrange: a review of Song B with the guitar off, a miss that kept
        // going and slipped in the bridge, then two clean reps of it
        let journal = try Journal.inMemory(knowing: songA, songB)
        let bridge = try journal.section("Bridge", of: songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [
                SessionStep.Plan(
                    step: .review, minutes: 10, item: .song(songB))
            ],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: false, coldRun: false, tempo: .song(atBPM: 100), guitar: .silent, in: step,
            at: Self.monday + 20)
        try journal.keepRunThrough(
            ReviewRun.Rating(
                kind: .review, ending: .keptGoing,
                slippedIn: ReviewRun.Part(id: bridge, name: "Bridge")),
            ofRunAt: Self.monday + 20, in: step)
        for offset in 2...3 {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 82), in: step,
                at: Self.monday + Double(offset) * 20)
        }
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 0)

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: Self.monday, duration: 86_400))
        let line = report.sessions.first?.steps.first?.line(cleanInARow: 5)

        // Assert
        #expect(
            line
                == "Once through at full speed (100 BPM), the song's guitar off: miss, kept going,"
                + " slipped in the Bridge · clean at 82, 82 BPM · best 2 in a row at 82")
    }

    @Test func aReviewSaysItsRunOnceMoreAfterTheLoop() throws {
        // Arrange: a review of Song B that missed, the bridge looped to 3
        // clean, then the song once more
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [
                SessionStep.Plan(
                    step: .review, minutes: 10, item: .song(songB))
            ],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: false, coldRun: false, tempo: .song(atBPM: 100), guitar: .silent, in: step,
            at: Self.monday + 20)
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: .stopped),
            ofRunAt: Self.monday + 20, in: step)
        for offset in 2...4 {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 83), in: step,
                at: Self.monday + Double(offset) * 20)
        }
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 100), guitar: .silent, in: step,
            at: Self.monday + 100)
        try journal.keepOnceMore(in: step)
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 0)

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: Self.monday, duration: 86_400))
        let line = report.sessions.first?.steps.first?.line(cleanInARow: 5)

        // Assert
        #expect(
            line
                == "Once through at full speed (100 BPM), the song's guitar off: miss, stopped"
                + " · clean at 83 ×3 BPM · best 3 in a row at 83 · then once more: clean at 100 BPM"
        )
    }

    @Test func aColdRunInAnotherKeySaysHowFar() throws {
        // Arrange: a cold run with Key a half step up, as a retuned guitar
        // or a singer's key would play it
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempo: .song(atBPM: 60), keyShiftSemitones: 1, in: step,
            at: Self.monday + 20)
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 0)

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: Self.monday, duration: 86_400))

        // Assert
        #expect(
            report.sessions.first?.steps.first?.line(cleanInARow: 5)
                == "Cold run clean at 60 BPM, with Key a half step up")
    }

    @Test func aColdRunSlowerThanTheTempoLastHeldSaysThatTempo() throws {
        // Arrange: Song A held at 70 for 5 clean in a row on Sunday, then
        // Monday's cold run clean at 64 and Tuesday's at 72
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let days: [(coldRun: Int, reps: [Int])] = [
            (66, Array(repeating: 70, count: 5)), (64, []), (72, []),
        ]
        for (index, played) in days.enumerated() {
            let start = Self.monday + Double(index - 1) * 86_400
            let session = try journal.startSession(
                for: sam, song: songA, steps: [(.song, 10)],
                at: start)
            let step = try #require(session.orderedSteps.first)
            for (offset, bpm) in ([played.coldRun] + played.reps).enumerated() {
                try journal.recordRep(
                    clean: true, coldRun: offset == 0, tempo: .song(atBPM: bpm), in: step,
                    at: start + Double(offset + 1) * 20)
            }
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: Self.monday, duration: 2 * 86_400),
            cleanInARow: 5)

        // Assert: under it, a clean cold run would read as a success
        #expect(
            report.sessions.map { $0.steps.first?.line(cleanInARow: 5) } == [
                "Cold run clean at 64 BPM (last held 70)", "Cold run clean at 72 BPM",
            ])
    }

    @Test func aColdRunSaysTheTempoHeldUpToItsOwnSession() throws {
        // Arrange: Song A held at 70 on Sunday; on Monday morning a cold
        // run at 64, then held at 76; that afternoon a cold run at 72, and
        // on Tuesday one at 74
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sessions: [(start: Date, coldRunThenReps: [Int])] = [
            (Self.monday - 86_400, [66] + Array(repeating: 70, count: 5)),
            (Self.monday, [64] + Array(repeating: 76, count: 5)),
            (Self.monday + 6 * 3_600, [72]), (Self.monday + 86_400, [74]),
        ]
        for played in sessions {
            let session = try journal.startSession(
                for: sam, song: songA, steps: [(.song, 10)],
                at: played.start)
            let step = try #require(session.orderedSteps.first)
            for (offset, bpm) in played.coldRunThenReps.enumerated() {
                try journal.recordRep(
                    clean: true, coldRun: offset == 0, tempo: .song(atBPM: bpm), in: step,
                    at: played.start + Double(offset + 1) * 20)
            }
            try journal.finish(session, at: played.start + 600, pausedSeconds: 0)
        }

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: Self.monday, duration: 2 * 86_400),
            cleanInARow: 5)

        // Assert: each against what was held before it began, the report's
        // own sessions included
        #expect(
            report.sessions.map { $0.steps.first?.line(cleanInARow: 5) } == [
                "Cold run clean at 64 BPM (last held 70) · clean at 76 ×5 BPM"
                    + " · held 5 in a row at 76",
                "Cold run clean at 72 BPM (last held 76)",
                "Cold run clean at 74 BPM (last held 76)",
            ])
    }

    @Test func aLongRunAtOneTempoIsCountedOnce() throws {
        // Arrange: a missed cold run, then six clean at 80
        let report = try Self.report(
            ofReps: [Rep(isClean: false, isColdRun: true, tempoBPM: 76)]
                + Array(repeating: Self.clean(at: 80), count: 6))

        // Act
        let line = report.sessions.first?.steps.first?.line(cleanInARow: 5)

        // Assert
        #expect(
            line == "Cold run not clean at 76 BPM · clean at 80 ×6 BPM · held 5 in a row at 80")
    }

    @Test func repsWithoutATempoAreCounted() throws {
        // Arrange
        let report = try Self.report(ofReps: [
            Self.clean(at: nil), Self.clean(at: 70), Self.missed(at: nil),
        ])

        // Act
        let line = report.sessions.first?.steps.first?.line(cleanInARow: 5)

        // Assert
        #expect(line == "2 clean, 1 at 70 BPM · 1 miss · best 2 in a row")
    }

    @Test func twoMissesAreSaidAsMisses() throws {
        // Arrange
        let report = try Self.report(ofReps: [
            Self.clean(at: 61), Self.missed(at: 67), Self.missed(at: 70),
        ])

        // Act
        let line = report.sessions.first?.steps.first?.line(cleanInARow: 5)

        // Assert
        #expect(line == "Clean at 61 BPM · misses at 67, 70 BPM")
    }

    @Test func aSessionSaysItsSongsFullSpeed() throws {
        // Act
        let report = try Self.report(ofReps: [Self.clean(at: 61)])

        // Assert
        #expect(report.sessions.first?.fullSpeedBPM == 100)
    }
}
