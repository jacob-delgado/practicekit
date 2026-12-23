import Foundation
import Journal
import PracticeVocabulary
import Testing

/// A song's recent days as Today reads the chosen song: its day
/// summaries, holding the lines the person's lines hold for it, its
/// sections named as the song names them now.
@MainActor
struct RecentSongPracticeTests {
    /// 2026-12-07 09:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_634_000)
    private static let day = 86_400.0
    private static let songA = SongID()
    private static let songB = SongID()

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A finished session of `person`'s on `song` on `days` after Monday,
    /// a clean rep at each of `tempos`, over `covering`: five alike in a
    /// row hold a tempo.
    private static func practice(
        _ song: SongID, by person: Person, day days: Int, at tempos: [Int],
        covering: RepCoverage = .wholeSong, in journal: Journal
    ) throws {
        let start = monday + Double(days) * day
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        for (minute, bpm) in tempos.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm), covering: covering,
                in: step, at: start + Double(minute + 1) * 60)
        }
        try journal.finish(session, at: start + 1_800, pausedSeconds: 0)
    }

    @Test func itIsTheSongsOwnDaysHoldingWhatThePersonsLinesHold() throws {
        // Arrange: Sam's Song A, the whole song on day 1 and the chorus on
        // day 3, renamed Hook since; beside it an open session of Sam's on
        // Song A, Sam's Song B and Alex's Song A
        let journal = try Journal.inMemory(knowing: Self.songA, Self.songB)
        let chorus = SongSection(name: "Chorus", start: 0, end: 10)
        try journal.setSections(SongSections([chorus]), of: Self.songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let held = { (bpm: Int) in Array(repeating: bpm, count: 5) }
        try Self.practice(Self.songA, by: sam, day: 1, at: held(80) + [90], in: journal)
        try Self.practice(
            Self.songA, by: sam, day: 3, at: held(70),
            covering: .section(id: chorus.id, name: "Chorus"), in: journal)
        _ = try journal.startSession(
            for: sam, song: Self.songA, steps: [(.song, 10)], at: Self.monday + 4 * Self.day)
        try Self.practice(Self.songB, by: sam, day: 2, at: held(120), in: journal)
        try Self.practice(Self.songA, by: alex, day: 2, at: held(110), in: journal)
        var hook = chorus
        hook.name = "Hook"
        try journal.setSections(SongSections([hook]), of: Self.songA)
        let monday = DayNumber(Self.monday, in: Self.calendar)
        let week = DateInterval(
            start: monday.start(in: Self.calendar), duration: 7 * Self.day)
        let lines = try journal.heldTempoLines(
            for: sam, in: week, inARow: PracticeMethod.cleanInARow, calendar: Self.calendar)

        // Act
        let practice = try journal.recentPractice(
            ofSong: Self.songA, for: sam, from: monday, calendar: Self.calendar)

        // Assert
        #expect(Set(practice.days.songs.keys.map(\.song)) == [Self.songA])
        #expect(practice.days.songs.count == 2)
        #expect(practice.lines.songs == lines.songs.filter { $0.key == Self.songA })
        #expect(practice.lines.sections == lines.sections.filter { $0.key == Self.songA })
        #expect(practice.lines.fastest == lines.fastest.filter { $0.key.song == Self.songA })
        #expect(practice.sectionNames == [chorus.id: "Hook"])
        #expect(
            practice.lastPlayed
                == DayTempo(day: Self.calendar.startOfDay(for: Self.monday + 3 * Self.day), bpm: 70)
        )
    }
}
