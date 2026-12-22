import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song these tests' reps play.
private let song = SongID()

/// What a stretch of reps held each day, as getting better compares it:
/// the method's five clean in a row, never one lucky run.
@MainActor
struct HeldTempoEachDayTests {
    /// 2026-12-07 00:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_601_600)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A rep played, clean or not, the cold run or not, at a tempo.
    private struct Played {
        var isClean = true
        var isColdRun = false
        let bpm: Int
    }

    /// `played`, one a second from `start`, as reps of one song step.
    private static func reps(_ played: [Played], from start: Date) throws -> [RepRecord] {
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        for (index, rep) in played.enumerated() {
            try journal.recordRep(
                clean: rep.isClean, coldRun: rep.isColdRun, tempo: .song(atBPM: rep.bpm), in: step,
                at: start + Double(index))
        }
        return step.orderedReps
    }

    @Test func eachDayHoldsItsFastestFiveCleanInARowNotItsFastestRun() throws {
        // Arrange: Monday 60 62 64 66 68 clean, then one lucky 90
        let reps = try Self.reps(
            [60, 62, 64, 66, 68, 90].map { Played(bpm: $0) }, from: Self.monday)

        // Act
        let held = Journal.heldTempoEachDay(of: reps, inARow: 5)

        // Assert: the best five held at 62, not the lucky 90
        #expect(held == [DayNumber(Self.monday, in: Self.calendar): 62])
    }

    @Test func aMissStartsTheCountAgainAndAColdRunIsLeftAside() throws {
        // Arrange: a clean cold run at 95, four at 70, a miss, five at 72
        let tuesday = Self.monday + 86_400
        let played =
            [Played(isColdRun: true, bpm: 95)] + Array(repeating: Played(bpm: 70), count: 4)
            + [Played(isClean: false, bpm: 72)] + Array(repeating: Played(bpm: 72), count: 5)
        let reps = try Self.reps(played, from: tuesday)

        // Act
        let held = Journal.heldTempoEachDay(of: reps, inARow: 5)

        // Assert
        #expect(held == [DayNumber(tuesday, in: Self.calendar): 72])
    }
}
