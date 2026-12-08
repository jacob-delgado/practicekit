import Foundation
import Journal
import Reports
import Testing

/// Each song's best clean tempo by day, at the top of a review.
@MainActor
struct ReportTempoTrendTests {
    private typealias Rep = PracticeReport.Rep

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static let monday = Date(timeIntervalSince1970: 1_796_032_800)

    /// A report on three days of Song A: Monday a cold run at 70, then
    /// clean at 60 and 64; Tuesday clean at 66 and a miss at 72; Wednesday
    /// a scale clean at 80 and the song with no tempo.
    private static func report() throws -> PracticeReport {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let cold = { Rep(isClean: true, isColdRun: true, tempoBPM: $0) }
        let clean = { Rep(isClean: true, isColdRun: false, tempoBPM: $0) }
        let missed = { Rep(isClean: false, isColdRun: false, tempoBPM: $0) }
        let days: [[(kind: String, reps: [Rep])]] = [
            [("song", [cold(70), clean(60), clean(64)])],
            [("song", [clean(66), missed(72)])],
            [("scale", [clean(80)]), ("song", [clean(nil)])],
        ]
        for (day, steps) in days.enumerated() {
            let start = monday + Double(day) * 86_400
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, songPath: "Songs/Song A",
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
            fullSpeeds: ["Songs/Song A": 92], calendar: calendar)
    }

    @Test func eachSongSaysItsBestCleanTempoEachDay() throws {
        // Arrange
        let report = try Self.report()

        // Act
        let trends = report.tempoTrends(calendar: Self.calendar)

        // Assert: cold runs, misses and the scale aside; a day with no
        // tempo left out
        #expect(trends.map(\.line) == ["Song A: 64, 66 BPM (full speed 92 BPM)"])
    }
}
