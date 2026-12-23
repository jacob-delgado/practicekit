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
    ) throws -> SectionID {
        let riff = try journal.section(
            SongSection(name: "Riff", start: seconds.lowerBound, end: seconds.upperBound),
            of: songA)
        try journal.markLoopRuns(over: seconds, ofSong: songA, for: person, asSection: riff)
        return riff
    }

    /// `person`'s held tempo lines around the day played.
    private static func lines(for person: Person, in journal: Journal) throws -> HeldTempoLines {
        try journal.heldTempoLines(
            for: person, in: DateInterval(start: noon - 2 * day, duration: 3 * day), inARow: 5,
            calendar: calendar)
    }

    @Test func runsOverALoopSavedAsASectionMakeItsLine() throws {
        // Arrange: five clean over a plain loop
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 90, count: 5), over: Array(repeating: Self.riff, count: 5), by: sam,
            in: journal)

        // Act: the loop saved as Riff
        let riff = try Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert
        #expect(
            try Self.lines(for: sam, in: journal).sections[songA] == [
                SectionTempos(
                    id: riff, name: "Riff",
                    days: [DayTempo(day: Self.calendar.startOfDay(for: Self.noon), bpm: 90)])
            ])
    }

    @Test func onlyRunsOverThatLoopAreMarked() throws {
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
        try Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert: held at 80, not the solo's 100 nor Song B's
        let riff = try Self.lines(for: sam, in: journal).sections[songA]?.first
        #expect(riff?.days.map(\.bpm) == [80])
    }

    @Test func aRunOverAnythingElseStaysAsItWas() throws {
        // Arrange: five clean of the whole song at 100, then five at 80
        // over a plain loop
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 100, count: 5) + Array(repeating: 80, count: 5),
            over: Array(repeating: nil, count: 5) + Array(repeating: Self.riff, count: 5),
            by: sam, in: journal)

        // Act
        try Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert: the whole song's runs are still the song's
        let lines = try Self.lines(for: sam, in: journal)
        #expect(lines.songs[songA]?.map(\.bpm) == [100])
        #expect(lines.sections[songA]?.first?.days.map(\.bpm) == [80])
    }

    @Test func anEarlierDaysRunsOverTheLoopAreMarkedToo() throws {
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
        try Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert: both days on Riff's line
        let riff = try Self.lines(for: sam, in: journal).sections[songA]?.first
        #expect(riff?.days.map(\.bpm) == [70, 80])
    }

    /// A review plays the song it reviews, whatever the session's song:
    /// its runs over the loop are that song's to mark.
    @Test(arguments: [(songB, songA, true), (songA, songB, false)])
    func aReviewsRunsOverTheLoopAreMarkedOnlyInTheSongReviewed(
        sessionOn song: SongID, reviewing reviewed: SongID, isMarked: Bool
    ) throws {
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
        let riff = try Self.saveAsRiff(62...68, for: sam, in: journal)

        // Assert
        #expect(
            review.orderedReps.map(\.coverage)
                == [isMarked ? .section(id: riff, name: "Riff") : .loop])
    }

    @Test func aSectionOfAnotherSongIsRefused() throws {
        // Arrange: Song B's riff
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let riff = try journal.section("Riff", of: songB)

        // Act & Assert
        #expect(throws: Journal.Failure.sectionUnknown) {
            try journal.markLoopRuns(over: 62...68, ofSong: songA, for: sam, asSection: riff)
        }
    }
}
