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

    /// A report on three days of Song A, its full speed `fullSpeed`, or no
    /// tempo (nil), each song rep at the share of 92 its BPM is:
    /// Monday a cold run at 70, then clean at 60, 62, 64, 66 and 68;
    /// Tuesday five clean at 66, a miss, then four clean at 70; Wednesday
    /// a scale five clean at 80 and the song three clean at 74.
    private static func report(fullSpeed: Int? = 92) throws -> PracticeReport {
        let journal = try Journal.inMemory(knowing: [songA: "Song A"])
        try journal.keep(songA, titled: "Song A", atFullSpeed: fullSpeed)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let cold = { Rep(isClean: true, isColdRun: true, tempoBPM: $0) }
        let clean = { Rep(isClean: true, isColdRun: false, tempoBPM: $0) }
        let missed = { Rep(isClean: false, isColdRun: false, tempoBPM: $0) }
        let days: [[(step: MethodStep, reps: [Rep])]] = [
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
                for: sam, song: songA,
                steps: steps.map { ($0.step, 5) }, at: start, calendar: calendar)
            for (step, planned) in zip(session.orderedSteps, steps) {
                for (offset, rep) in planned.reps.enumerated() {
                    try journal.recordRep(
                        clean: rep.isClean, coldRun: rep.isColdRun,
                        tempo: step.step == .scale
                            ? rep.tempoBPM.map { .metronome(bpm: $0) } ?? .unmeasured
                            : rep.tempoBPM.map { .song(speed: Double($0) / 92) } ?? .unmeasured,
                        in: step, at: start + Double(offset + 1) * 20)
                }
            }
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        return try PracticeReport.make(
            from: journal, for: sam,
            in: DateInterval(start: calendar.startOfDay(for: monday), duration: 3 * 86_400),
            cleanInARow: 5,
            calendar: calendar)
    }

    /// Two songs of one title, gone from the library, both found at 100
    /// and played five clean at 60 on Monday.
    @Test func twoSongsOfOneTitleKeepATrendEach() throws {
        // Arrange
        let (first, second) = (SongID(), SongID())
        let journal = try Journal(storage: .inMemory)
        try journal.know(first, titled: "Intro")
        try journal.know(second, titled: "Intro")
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (offset, song) in [first, second].enumerated() {
            let start = Self.monday + Double(offset) * 3_600
            let session = try journal.startSession(
                for: sam, song: song, steps: [(.song, 5)], at: start, calendar: Self.calendar)
            let step = try #require(session.orderedSteps.first)
            for rep in 1...5 {
                try journal.recordRep(
                    clean: true, coldRun: false, tempo: .song(atBPM: 60), in: step,
                    at: start + Double(rep) * 20)
            }
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        let report = try PracticeReport.make(
            from: journal, for: sam,
            in: DateInterval(start: Self.calendar.startOfDay(for: Self.monday), duration: 86_400),
            cleanInARow: 5, calendar: Self.calendar)

        // Act
        let trends = report.tempoTrends()

        // Assert: each at its own full speed, which the journal keeps
        let line = "Intro (full speed 100 BPM): 60 BPM on \(Self.said(Self.monday)) (60%)"
        #expect(trends.map(\.line) == [line, line])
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

    /// A run keeps its share of the song's full speed: on a song with no
    /// tempo it has no BPM to trend until one is confirmed.
    @Test func aSongWithNoTempoHasNoTrendYet() throws {
        // Arrange
        let report = try Self.report(fullSpeed: nil)

        // Act
        let trends = report.tempoTrends()

        // Assert
        #expect(trends.isEmpty)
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
