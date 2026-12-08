import Foundation
import Journal
import Testing

@MainActor
struct BestTempoTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)  // 2026-12-07 00:00 UTC
    private static let week = DateInterval(start: monday, duration: 7 * 86_400)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A clean rep in the session's step at `step`.
    private struct Played {
        let step: Int
        let bpm: Int
        var coldRun = false
    }

    /// A finished session on `song` at `date` with reps of (clean, BPM).
    private static func practice(
        _ journal: Journal, _ person: Person, song: String, at date: Date,
        reps: [(Bool, Int?)]
    ) throws {
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, songPath: song, steps: [("song", 10)], at: date)
        let step = try #require(session.orderedSteps.first)
        for (index, rep) in reps.enumerated() {
            try journal.recordRep(
                clean: rep.0, coldRun: false, tempoBPM: rep.1, in: step,
                at: date + Double(index + 1))
        }
        try journal.finish(session, at: date + 600, pausedSeconds: 0)
    }

    @Test func eachDayKeepsItsFastestCleanTempoForTheSong() throws {
        // Arrange: Monday a missed 100 and clean 80 and 90; Wednesday clean 95;
        // another song's 120 the same day
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, song: "Song A", at: Self.monday + 3_600,
            reps: [(false, 100), (true, 80), (true, 90)])
        try Self.practice(
            journal, sam, song: "Song A", at: Self.monday + 2 * 86_400 + 3_600,
            reps: [(true, 95), (true, nil)])
        try Self.practice(
            journal, sam, song: "Song B", at: Self.monday + 3_600, reps: [(true, 120)])

        // Act
        let best = try journal.bestCleanTempos(
            on: "Song A", for: sam, in: Self.week, calendar: Self.calendar)

        // Assert
        #expect(
            best == [
                DayTempo(day: Self.monday, bpm: 90),
                DayTempo(day: Self.monday + 2 * 86_400, bpm: 95),
            ])
    }

    @Test func repsWithoutATempoGiveNoPoint() throws {
        // Arrange: blank is not zero
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, song: "Song A", at: Self.monday, reps: [(true, nil)])

        // Act & Assert
        #expect(
            try journal.bestCleanTempos(
                on: "Song A", for: sam, in: Self.week, calendar: Self.calendar
            ).isEmpty)
    }

    @Test func onlyTheSongsWarmRunsCount() throws {
        // Arrange: the scale at 80, the warm-up at 60, a review of another
        // song at 100 and the cold run at 90, around the song's clean 72
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 30, songPath: "Song A",
            steps: [("warmUp", 5), ("scale", 5), ("song", 10), ("review", 5)], at: Self.monday)
        let steps = session.orderedSteps
        let reps = [
            Played(step: 0, bpm: 60), Played(step: 1, bpm: 80),
            Played(step: 2, bpm: 90, coldRun: true), Played(step: 2, bpm: 72),
            Played(step: 3, bpm: 100),
        ]
        for (index, rep) in reps.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: rep.coldRun, tempoBPM: rep.bpm, in: steps[rep.step],
                at: Self.monday + Double(index + 1))
        }
        try journal.finish(session, at: Self.monday + 1_800, pausedSeconds: 0)

        // Act
        let best = try journal.bestCleanTempos(
            on: "Song A", for: sam, in: Self.week, calendar: Self.calendar)

        // Assert
        #expect(best == [DayTempo(day: Self.monday, bpm: 72)])
    }

    @Test func aSessionWhoseSongHadOnlyAColdRunHasNoCleanSongRuns() throws {
        // Arrange: a clean scale and a clean cold run, then only misses
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 30, songPath: "Song A",
            steps: [("scale", 5), ("song", 10)], at: Self.monday)
        let steps = session.orderedSteps
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: 80, in: steps[0], at: Self.monday + 1)
        try journal.recordRep(
            clean: true, coldRun: true, tempoBPM: 90, in: steps[1], at: Self.monday + 2)
        try journal.recordRep(
            clean: false, coldRun: false, tempoBPM: 90, in: steps[1], at: Self.monday + 3)

        // Act
        let runs = session.cleanSongRuns

        // Assert
        #expect(runs.isEmpty)
    }
}
