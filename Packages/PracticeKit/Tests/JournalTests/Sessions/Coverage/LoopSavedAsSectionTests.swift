import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// Runs over a plain loop, marked as the section the loop was saved as,
/// are charted as that section's: every run of the person's over that
/// loop of the song, earlier days' too.
@MainActor
struct LoopSavedAsSectionTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400
    private static let riff = RepLoop(seconds: 62...68, leeway: 2)
    private static let solo = RepLoop(seconds: 120...130, leeway: 2)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A finished session on `song` at noon `days` from today, its one
    /// step on the song, with a clean warm run at each of `bpms` over
    /// `loops`, the whole song where nil.
    private static func play(
        _ bpms: [Int], over loops: [RepLoop?], of song: SongID = songA, daysOn days: Int = 0,
        by person: Person, in journal: Journal
    ) throws {
        let start = noon + Double(days) * day
        let session = try journal.startSession(
            for: person, song: song,
            steps: [.init(step: .song, minutes: 10)], at: start, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        for (offset, (bpm, loop)) in zip(bpms, loops).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm),
                covering: loop == nil ? .wholeSong : .loop, over: loop, in: step,
                at: start + Double(offset + 1))
        }
        try journal.finish(session, at: start + 600, pausedSeconds: 0)
    }

    /// The loop over `seconds` saved as the section Riff of Song A; its
    /// identity.
    @discardableResult
    private static func saveAsRiff(
        _ seconds: ClosedRange<Double>, for person: Person, in journal: Journal
    ) async throws -> SectionID {
        let riff = try journal.section(
            SongSection(name: "Riff", start: seconds.lowerBound, end: seconds.upperBound),
            of: songA)
        try await journal.markLoopRuns(over: seconds, ofSong: songA, for: person, asSection: riff)
        return riff
    }

    /// `person`'s held tempo lines around the day played, and the `days`
    /// before it.
    private static func lines(
        for person: Person, in journal: Journal, days: Int = 2
    ) throws -> HeldTempoLines {
        try journal.heldTempoLines(
            for: person,
            in: DateInterval(start: noon - Double(days) * day, duration: Double(days + 1) * day),
            inARow: 5, calendar: calendar)
    }

    @Test func runsOverALoopSavedAsASectionMakeItsLine() async throws {
        // Arrange: five clean over a plain loop
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 90, count: 5), over: Array(repeating: Self.riff, count: 5), by: sam,
            in: journal)

        // Act: the loop saved as Riff
        let riff = try await Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert
        #expect(
            try Self.lines(for: sam, in: journal).sections[songA] == [
                SectionTempos(
                    id: riff, name: "Riff",
                    days: [DayTempo(day: Self.calendar.startOfDay(for: Self.noon), bpm: 90)])
            ])
    }

    @Test func onlyRunsOverThatLoopAreMarked() async throws {
        // Arrange: five clean at 100 looping the solo, then five at 80
        // looping the riff, and five at 100 looping the riff in another song
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 100, count: 5) + Array(repeating: 80, count: 5),
            over: Array(repeating: Self.solo, count: 5) + Array(repeating: Self.riff, count: 5),
            by: sam, in: journal)
        try Self.play(
            Array(repeating: 100, count: 5), over: Array(repeating: Self.riff, count: 5),
            of: songB, by: sam, in: journal)

        // Act: the riff saved as Riff
        try await Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert: held at 80, not the solo's 100 nor Song B's
        let riff = try Self.lines(for: sam, in: journal).sections[songA]?.first
        #expect(riff?.days.map(\.bpm) == [80])
    }

    @Test func aRunOverAnythingElseStaysAsItWas() async throws {
        // Arrange: five clean of the whole song at 100, then five at 80
        // over a plain loop
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 100, count: 5) + Array(repeating: 80, count: 5),
            over: Array(repeating: nil, count: 5) + Array(repeating: Self.riff, count: 5),
            by: sam, in: journal)

        // Act
        try await Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert: the whole song's runs are still the song's
        let lines = try Self.lines(for: sam, in: journal)
        #expect(lines.songs[songA]?.map(\.bpm) == [100])
        #expect(lines.sections[songA]?.first?.days.map(\.bpm) == [80])
    }

    @Test func anEarlierDaysRunsOverTheLoopAreMarkedToo() async throws {
        // Arrange: yesterday five at 70 over the riff nudged by a beat,
        // today five at 80 over it
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let nudged = RepLoop(seconds: 62.5...68.5, leeway: 2)
        try Self.play(
            Array(repeating: 70, count: 5), over: Array(repeating: nudged, count: 5),
            daysOn: -1, by: sam, in: journal)
        try Self.play(
            Array(repeating: 80, count: 5), over: Array(repeating: Self.riff, count: 5), by: sam,
            in: journal)

        // Act
        try await Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert: both days on Riff's line
        let riff = try Self.lines(for: sam, in: journal).sections[songA]?.first
        #expect(riff?.days.map(\.bpm) == [70, 80])
    }

    /// A review plays the song it reviews, whatever the session's song:
    /// its runs over the loop are that song's to mark.
    @Test(arguments: [(songB, songA, true), (songA, songB, false)])
    func aReviewsRunsOverTheLoopAreMarkedOnlyInTheSongReviewed(
        sessionOn song: SongID, reviewing reviewed: SongID, isMarked: Bool
    ) async throws {
        // Arrange: a session on `song` reviewing `reviewed` over the riff
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: song, steps: [.init(step: .review, minutes: 5, item: .song(reviewed))],
            at: Self.noon, calendar: Self.calendar)
        let review = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), covering: .loop, over: Self.riff,
            in: review, at: Self.noon + 1)
        try journal.finish(session, at: Self.noon + 600, pausedSeconds: 0)

        // Act: Song A's riff saved as Riff
        let riff = try await Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert
        #expect(
            review.orderedReps.map(\.coverage)
                == [isMarked ? .section(id: riff, name: "Riff") : .loop])
    }

    @Test func aSectionOfAnotherSongIsRefused() async throws {
        // Arrange: Song B's riff
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let riff = try journal.section("Riff", of: songB)

        // Act & Assert
        await #expect(throws: Journal.Failure.sectionUnknown) {
            try await journal.markLoopRuns(over: 62...68, ofSong: songA, for: sam, asSection: riff)
        }
    }

    /// A decade of a song's runs marked in one write held the main actor
    /// for seconds: they are marked a span of days a write, newest first,
    /// each write folding its days afresh.
    @Test func theRunsAreMarkedASpanOfDaysAWriteNewestFirst() async throws {
        // Arrange: five clean over the riff on each of four days, three
        // days apart, at 70, 80, 90 and 100
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (days, bpm) in [(-9, 70), (-6, 80), (-3, 90), (0, 100)] {
            try Self.play(
                Array(repeating: bpm, count: 5), over: Array(repeating: Self.riff, count: 5),
                daysOn: days, by: sam, in: journal)
        }
        let riff = try journal.section(SongSection(name: "Riff", start: 62, end: 68), of: songA)
        var heldAfterEachWrite: [[Int]] = []

        // Act: four days a write
        try await journal.markLoopRuns(
            over: 62...68, ofSong: songA, for: sam, asSection: riff, daysASlice: 4,
            between: {
                let line = try Self.lines(for: sam, in: journal, days: 10).sections[songA]?.first
                heldAfterEachWrite.append(line?.days.map(\.bpm) ?? [])
            })

        // Assert: today's and three days back first, then six, then nine
        #expect(heldAfterEachWrite == [[90, 100], [80, 90, 100], [70, 80, 90, 100]])
    }

    /// What each write marks, counted: its span's runs and no others,
    /// however long the history, where the timings' wall clock moves with
    /// whatever else the Mac does.
    @Test func eachWriteMarksTheRunsOfItsSpanAlone() async throws {
        // Arrange: five clean over the riff and one over the solo on each
        // of four days, three days apart
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for days in [-9, -6, -3, 0] {
            try Self.play(
                Array(repeating: 90, count: 6),
                over: Array(repeating: Self.riff, count: 5) + [Self.solo], daysOn: days, by: sam,
                in: journal)
        }
        let riff = try journal.section(SongSection(name: "Riff", start: 62, end: 68), of: songA)
        var markedAfterEachWrite: [Int] = []

        // Act: four days a write
        try await journal.markLoopRuns(
            over: 62...68, ofSong: songA, for: sam, asSection: riff, daysASlice: 4,
            between: { markedAfterEachWrite.append(try Self.runsMarked(by: sam, in: journal)) })

        // Assert: today's and three days back's ten, then six's five, then
        // nine's five; never the solo's
        #expect(markedAfterEachWrite == [10, 15, 20])
    }

    /// How many of `person`'s runs in the last 30 days cover a section.
    private static func runsMarked(by person: Person, in journal: Journal) throws -> Int {
        try journal.sessions(
            for: person, in: DateInterval(start: noon - 30 * day, end: noon + day)
        )
        .flatMap(\.orderedSteps).flatMap(\.orderedReps)
        .count {
            if case .section = $0.coverage { true } else { false }
        }
    }

    @Test func aMarkingStoppedPartWayLeavesTheDaysNotReachedTheLoops() async throws {
        // Arrange: five clean over the riff today and nine days back
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (days, bpm) in [(-9, 70), (0, 100)] {
            try Self.play(
                Array(repeating: bpm, count: 5), over: Array(repeating: Self.riff, count: 5),
                daysOn: days, by: sam, in: journal)
        }
        let riff = try journal.section(SongSection(name: "Riff", start: 62, end: 68), of: songA)

        // Act: stopped after the first write
        await #expect(throws: CancellationError.self) {
            try await journal.markLoopRuns(
                over: 62...68, ofSong: songA, for: sam, asSection: riff, daysASlice: 4,
                between: { throw CancellationError() })
        }

        // Assert: today's runs are Riff's; nine days back, still the loop's
        let line = try Self.lines(for: sam, in: journal, days: 10).sections[songA]?.first
        #expect(line?.days.map(\.bpm) == [100])
    }

    /// Quit, or choosing another library, waits for a marking under way
    /// (`longWritesEnded`), so it never leaves one part-way: some days'
    /// runs the section's, the rest the loop's.
    @Test func leavingWaitsForAMarkingUnderWayToEnd() async throws {
        // Arrange: five clean over the riff today and nine days back
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (days, bpm) in [(-9, 70), (0, 100)] {
            try Self.play(
                Array(repeating: bpm, count: 5), over: Array(repeating: Self.riff, count: 5),
                daysOn: days, by: sam, in: journal)
        }
        let riff = try journal.section(SongSection(name: "Riff", start: 62, end: 68), of: songA)
        var leaving: Task<[Int]?, any Error>?

        // Act: leaving begins after the first write, between two
        try await journal.markLoopRuns(
            over: 62...68, ofSong: songA, for: sam, asSection: riff, daysASlice: 4,
            between: {
                if leaving == nil {
                    leaving = Task {
                        await journal.longWritesEnded()
                        let line = try Self.lines(for: sam, in: journal, days: 10)
                        return line.sections[songA]?.first?.days.map(\.bpm)
                    }
                }
                // As the app's main actor turns between writes.
                for _ in 0..<3 { await Task.yield() }
            })

        // Assert: by the time leaving goes on, both days' runs are Riff's
        #expect(try await #require(leaving).value == [70, 100])
    }

    /// A section removed as its runs are marked, none marked yet so it is
    /// deleted, not retired, ends the marking quietly, and Try Again marks
    /// nothing: no run is left to make its line.
    @Test func aSectionRemovedPartWayEndsItsMarkingQuietly() async throws {
        // Arrange: the riff played nine days back; today, the whole song
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 70, count: 5), over: Array(repeating: Self.riff, count: 5),
            daysOn: -9, by: sam, in: journal)
        try Self.play([100], over: [nil], by: sam, in: journal)
        let riff = try journal.section(SongSection(name: "Riff", start: 62, end: 68), of: songA)

        // Act: removed after the first write, which found nothing to mark
        try await journal.markLoopRuns(
            over: 62...68, ofSong: songA, for: sam, asSection: riff, daysASlice: 4,
            between: { try journal.setSections(SongSections(), of: songA) })
        try await journal.markLoopRuns(over: 62...68, ofSong: songA, for: sam, asSection: riff)

        // Assert: nine days back, still the loop's
        let line = try Self.lines(for: sam, in: journal, days: 10).sections[songA]?.first
        #expect(line == nil)
    }
}

/// What a marking reads and writes again: a span's runs alone, and every
/// span once more after a failure part-way.
extension LoopSavedAsSectionTests {
    /// Each write fetches the runs over a loop of its own span of days
    /// alone, never the person's whole history filtered after: counted as
    /// rows fetched, which the runs marked can't show.
    @Test func eachWriteFetchesOnlyTheLoopRunsOfItsSpan() async throws {
        // Arrange: five clean over the riff and one over the solo on each
        // of four days, three days apart
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for days in [-9, -6, -3, 0] {
            try Self.play(
                Array(repeating: 90, count: 6),
                over: Array(repeating: Self.riff, count: 5) + [Self.solo], daysOn: days, by: sam,
                in: journal)
        }
        let riff = try journal.section(SongSection(name: "Riff", start: 62, end: 68), of: songA)
        var fetched: [Int] = []

        // Act: four days a write
        try await journal.markLoopRuns(
            over: 62...68, ofSong: songA, for: sam, asSection: riff, daysASlice: 4,
            between: {}, fetched: { fetched.append($0) })

        // Assert: today's and three days back's twelve, then six's six,
        // then nine's six, the solo's among them
        #expect(fetched == [12, 6, 6])
    }

    /// A marking that failed part-way, its first span written, is tried
    /// again whole, by Try Again or at Quit, and marks every span: the
    /// days the first reached are marked again as they were.
    @Test func aMarkingTriedAgainAfterFailingPartWayMarksEverySpan() async throws {
        // Arrange: five clean over the riff today and nine days back, the
        // marking failed after its first write
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (days, bpm) in [(-9, 70), (0, 100)] {
            try Self.play(
                Array(repeating: bpm, count: 5), over: Array(repeating: Self.riff, count: 5),
                daysOn: days, by: sam, in: journal)
        }
        let riff = try journal.section(SongSection(name: "Riff", start: 62, end: 68), of: songA)
        await #expect(throws: CocoaError.self) {
            try await journal.markLoopRuns(
                over: 62...68, ofSong: songA, for: sam, asSection: riff, daysASlice: 4,
                between: { throw CocoaError(.fileWriteOutOfSpace) })
        }

        // Act
        try await journal.markLoopRuns(
            over: 62...68, ofSong: songA, for: sam, asSection: riff, daysASlice: 4)

        // Assert: both days' runs are Riff's, each day's once
        let line = try Self.lines(for: sam, in: journal, days: 10).sections[songA]?.first
        #expect(line?.days.map(\.bpm) == [70, 100])
        #expect(try Self.runsMarked(by: sam, in: journal) == 10)
    }
}
