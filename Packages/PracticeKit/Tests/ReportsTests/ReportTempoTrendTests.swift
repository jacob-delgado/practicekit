import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// Each song's tempo held for clean runs in a row each day, at the top of
/// a review.
@MainActor
struct ReportTempoTrendTests {
    private typealias Rep = PracticeReport.Rep

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static let monday = Date(timeIntervalSince1970: 1_796_032_800)

    /// A report on three days of Song A, its full speed `fullSpeed`:
    /// Monday a cold run at 70, then clean at 60, 62, 64, 66 and 68;
    /// Tuesday five clean at 66, a miss, then four clean at 70; Wednesday
    /// a scale five clean at 80 and the song three clean at 74.
    private static func report(fullSpeed: Int? = 92) throws -> PracticeReport {
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let cold = { Rep(isClean: true, isColdRun: true, tempoBPM: $0) }
        let clean = { Rep(isClean: true, isColdRun: false, tempoBPM: $0) }
        let missed = { Rep(isClean: false, isColdRun: false, tempoBPM: $0) }
        let days: [[(kind: StepKind, reps: [Rep])]] = [
            [(.song, [cold(70)] + [60, 62, 64, 66, 68].map(clean))],
            [
                (
                    .song,
                    Array(repeating: clean(66), count: 5) + [missed(72)]
                        + [70, 70, 70, 70].map(clean)
                )
            ],
            [(.scale, Array(repeating: clean(80), count: 5)), (.song, [74, 74, 74].map(clean))],
        ]
        for (day, steps) in days.enumerated() {
            let start = monday + Double(day) * 86_400
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, song: songA,
                steps: steps.map { ($0.kind, 5) }, at: start)
            for (step, planned) in zip(session.orderedSteps, steps) {
                for (offset, rep) in planned.reps.enumerated() {
                    try journal.recordRep(
                        clean: rep.isClean, coldRun: rep.isColdRun, tempoBPM: rep.tempoBPM,
                        in: step,
                        at: start + Double(offset + 1) * 20)
                }
            }
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        return try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: monday, duration: 3 * 86_400),
            titles: [songA: "Song A"], fullSpeeds: fullSpeed.map { [songA: $0] } ?? [:],
            cleanInARow: 5,
            calendar: calendar)
    }

    /// "Nov 30", as the review names a day.
    private static func said(_ day: Date) -> String {
        day.formatted(Date.FormatStyle(timeZone: calendar.timeZone).month(.abbreviated).day())
    }

    @Test func eachSongSaysTheTempoItHeldForCleanRunsInARowEachDay() throws {
        // Arrange
        let report = try Self.report()

        // Act
        let trends = report.tempoTrends()

        // Assert: a run held at its slowest rep's tempo; the cold run, the
        // four after a miss and the scale aside; a day that held none left
        // out
        let days = trends.first?.days.map { ($0.day, $0.bpm) } ?? []
        let start = Self.calendar.startOfDay(for: Self.monday)
        #expect(days.map(\.0) == [start, start + 86_400])
        #expect(days.map(\.1) == [60, 66])
        let (monday, tuesday) = (Self.said(Self.monday), Self.said(Self.monday + 86_400))
        #expect(
            trends.map(\.line) == [
                "Song A (full speed 92 BPM): 60 BPM on \(monday) (65%), 66 BPM on \(tuesday) (72%)"
            ])
    }

    @Test func aSongWithoutAFullSpeedSaysItsTempoAlone() throws {
        // Arrange
        let report = try Self.report(fullSpeed: nil)

        // Act
        let trends = report.tempoTrends()

        // Assert
        let (monday, tuesday) = (Self.said(Self.monday), Self.said(Self.monday + 86_400))
        #expect(trends.map(\.line) == ["Song A: 60 BPM on \(monday), 66 BPM on \(tuesday)"])
    }

    @Test(arguments: [
        (91, 92, "99%"), (92, 92, "full speed"), (96, 92, "full speed"), (1, Int.max, "0%"),
        (Int.max, 1, "full speed"),
    ])
    func aTempoNearFullSpeedIsNeverRoundedUpToIt(bpm: Int, fullSpeed: Int, said: String) {
        // Act
        let share = FullSpeedShare(bpm: bpm, fullSpeedBPM: fullSpeed)

        // Assert
        #expect(share?.said == said)
    }

    /// A report comes from another Mac, so its numbers can be anything.
    @Test(arguments: [
        (-5, 0), (-9_000_000_000_000_000_000, 1), (Int.min, Int.max), (Int.max, Int.min),
        (0, 92), (60, 0), (Int.min, Int.min),
    ])
    func aTempoOrFullSpeedOfNothingHasNoShare(bpm: Int, fullSpeed: Int) {
        // Act
        let share = FullSpeedShare(bpm: bpm, fullSpeedBPM: fullSpeed)

        // Assert
        #expect(share == nil)
    }
}
