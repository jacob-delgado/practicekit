import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()
/// Song A's chorus, as the journal keeps it.
private let chorus = SongSection(name: "Chorus", start: 30, end: 45)
/// Song A's verse, as the journal keeps it.
private let verse = SongSection(name: "Verse", start: 0, end: 30)
/// Their identities, as history names them.
private let (chorusID, verseID) = (chorus.id, verse.id)

/// A journal that knows Song A, with its verse and chorus, and Song B.
@MainActor
private func songsJournal() throws -> Journal {
    let journal = try Journal.inMemory(knowing: songA, songB)
    try journal.setSections(SongSections([verse, chorus]), of: songA)
    return journal
}

@MainActor
struct BestTempoTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)
    private static let week = DateInterval(start: monday, duration: 7 * 86_400)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A finished session on `song` at `date`: its step of `kind` played
    /// `reps` of (clean, BPM), after a cold run at `coldRun` if given,
    /// clean unless `coldRunMissed`.
    private static func practice(
        _ journal: Journal, _ person: Person, song: SongID, at date: Date,
        reps: [(Bool, Int?)], kind: MethodStep = .song, coldRun: Int? = nil,
        coldRunMissed: Bool = false
    ) throws {
        let session = try journal.startSession(
            for: person, song: song, steps: [(kind, 10)], at: date, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        if let coldRun {
            try journal.recordRep(
                clean: !coldRunMissed, coldRun: true, tempo: .played(atBPM: coldRun, in: step),
                in: step, at: date)
        }
        for (index, rep) in reps.enumerated() {
            try journal.recordRep(
                clean: rep.0, coldRun: false, tempo: .played(atBPM: rep.1, in: step), in: step,
                at: date + Double(index + 1))
        }
        try journal.finish(session, at: date + 600, pausedSeconds: 0)
    }

    private static func lines(_ journal: Journal, _ person: Person) throws -> [SongID: [DayTempo]] {
        try journal.heldTempoLines(
            for: person, in: week, inARow: 5, calendar: calendar
        ).songs
    }

    @Test func eachDayKeepsTheFastestTempoHeldForFiveCleanInARow() throws {
        // Arrange: Monday 70 72 72 74 75 76 clean, the last five held at
        // 72; Wednesday 80 five times
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday + 3_600,
            reps: [70, 72, 72, 74, 75, 76].map { (true, $0) })
        try Self.practice(
            journal, sam, song: songA, at: Self.monday + 2 * 86_400 + 3_600,
            reps: Array(repeating: (true, 80), count: 5))

        // Act
        let lines = try Self.lines(journal, sam)

        // Assert
        #expect(
            lines == [
                songA: [
                    DayTempo(day: Self.monday, bpm: 72),
                    DayTempo(day: Self.monday + 2 * 86_400, bpm: 80),
                ]
            ])
    }

    /// The faint dot beside the line: a day's fastest clean run alone,
    /// which the line's five in a row would never show.
    @Test func eachDayKeepsItsFastestCleanRunAlone() throws {
        // Arrange: a clean cold run at 95, then 70 72 76 clean, a miss at
        // 90, and 74 clean
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday + 3_600,
            reps: [(true, 70), (true, 72), (true, 76), (false, 90), (true, 74)], coldRun: 95)

        // Act
        let held = try journal.heldTempoLines(
            for: sam, in: Self.week, inARow: 5, calendar: Self.calendar)

        // Assert: the cold run and the miss aside, though faster
        #expect(
            held.fastest[TempoLine(song: songA, sectionID: nil)] == [
                DayTempo(day: Self.monday, bpm: 76)
            ])
        #expect(held.songs.isEmpty)
    }

    @Test func aMissStartsTheCountAgain() throws {
        // Arrange: four clean, a miss, four clean
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let four = Array(repeating: (true, Optional(90)), count: 4)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday, reps: four + [(false, 90)] + four)

        // Act & Assert: no single fast clean run stands in for five
        #expect(try Self.lines(journal, sam).isEmpty)
    }

    @Test func aRunWithoutATempoStartsTheCountAgain() throws {
        // Arrange: four clean at 90, one clean without a tempo, one at 90:
        // blank is not zero, nor is it skipped
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let four = Array(repeating: (true, Optional(90)), count: 4)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday, reps: four + [(true, nil), (true, 90)])

        // Act & Assert
        #expect(try Self.lines(journal, sam).isEmpty)
    }

    @Test func onlyTheSongsWarmRunsCount() throws {
        // Arrange: a clean cold run at 90 before four clean at 72; the scale
        // five times at 80
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday,
            reps: Array(repeating: (true, 72), count: 4), coldRun: 90)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday + 3_600,
            reps: Array(repeating: (true, 80), count: 5), kind: .scale)

        // Act & Assert: the cold run isn't one of five, nor is the scale
        #expect(try Self.lines(journal, sam).isEmpty)
    }

    @Test func eachSongHasItsOwnLine() throws {
        // Arrange
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (offset, song) in [songA, songB].enumerated() {
            try Self.practice(
                journal, sam, song: song, at: Self.monday + Double(offset) * 3_600,
                reps: Array(repeating: (true, 60 + offset * 30), count: 5))
        }

        // Act
        let lines = try Self.lines(journal, sam)

        // Assert
        #expect(
            lines == [
                songA: [DayTempo(day: Self.monday, bpm: 60)],
                songB: [DayTempo(day: Self.monday, bpm: 90)],
            ])
    }

    @Test func aColdRunsTempoIsKeptAndReadBack() throws {
        // Arrange
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: missed at 72
        try Self.practice(
            journal, sam, song: songA, at: Self.monday, reps: [], coldRun: 72,
            coldRunMissed: true)

        // Assert
        let session = try #require(try journal.sessions(for: sam, in: Self.week).first)
        let cold = try #require(session.orderedSteps.first?.orderedReps.first)
        #expect(cold.isColdRun && !cold.isClean && cold.tempoBPM == 72)
    }

    @Test func aPartsCleanRunsAreNotTheSongsLine() throws {
        // Arrange: the whole song held at 70; its chorus alone at 95 the
        // same day
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday,
            reps: Array(repeating: (true, 70), count: 5))
        let chorus = try journal.startSession(
            for: sam, song: songA,
            steps: [
                .init(
                    step: .song, minutes: 10, item: .section(id: chorusID))
            ],
            at: Self.monday + 3_600, calendar: Self.calendar)
        let step = try #require(chorus.orderedSteps.first)
        for index in 0..<5 {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 95),
                covering: .section(id: chorusID, name: "Chorus"), in: step,
                at: Self.monday + 3_601 + Double(index))
        }
        try journal.finish(chorus, at: Self.monday + 4_200, pausedSeconds: 0)

        // Act
        let lines = try Self.lines(journal, sam)

        // Assert: a clean chorus is not a clean song
        #expect(lines == [songA: [DayTempo(day: Self.monday, bpm: 70)]])
    }

    @Test func eachDaysColdRunIsAPointApartFromTheHeldLine() throws {
        // Arrange: Monday clean at 72, then five warm at 80; Tuesday missed
        // at 75; Wednesday clean at 78
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday,
            reps: Array(repeating: (true, 80), count: 5), coldRun: 72)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday + 86_400, reps: [], coldRun: 75,
            coldRunMissed: true)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday + 2 * 86_400, reps: [], coldRun: 78)

        // Act
        let coldRuns = try journal.coldRuns(for: sam, in: Self.week, calendar: Self.calendar)

        // Assert: each, clean or not, and the line still only the warm reps'
        #expect(
            coldRuns == [
                songA: [
                    ColdRunPoint(day: Self.monday, bpm: 72, isClean: true, guitar: .heard),
                    ColdRunPoint(
                        day: Self.monday + 86_400, bpm: 75, isClean: false, guitar: .heard),
                    ColdRunPoint(
                        day: Self.monday + 2 * 86_400, bpm: 78, isClean: true, guitar: .heard),
                ]
            ])
        #expect(try Self.lines(journal, sam) == [songA: [DayTempo(day: Self.monday, bpm: 80)]])
    }

    @Test func aDaysFirstColdRunOfTheWholeSongIsItsPoint() throws {
        // Arrange: Monday, a clean cold run at 70 and a second sitting's at
        // 90; Tuesday, the chorus's alone at 95
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, song: songA, at: Self.monday, reps: [], coldRun: 70)
        try Self.practice(
            journal, sam, song: songA, at: Self.monday + 3_600, reps: [], coldRun: 90)
        let chorus = try journal.startSession(
            for: sam, song: songA,
            steps: [
                .init(
                    step: .song, minutes: 10, item: .section(id: chorusID))
            ],
            at: Self.monday + 86_400, calendar: Self.calendar)
        let step = try #require(chorus.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempo: .song(atBPM: 95),
            covering: .section(id: chorusID, name: "Chorus"), in: step, at: Self.monday + 86_400)
        try journal.finish(chorus, at: Self.monday + 87_000, pausedSeconds: 0)

        // Act
        let coldRuns = try journal.coldRuns(for: sam, in: Self.week, calendar: Self.calendar)

        // Assert: the day's first, and never a part's
        #expect(
            coldRuns == [
                songA: [ColdRunPoint(day: Self.monday, bpm: 70, isClean: true, guitar: .heard)]
            ])
    }

    @Test func aColdRunWithKeyMovedSaysSo() throws {
        // Arrange: Monday's cold run a whole step up
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [.init(step: .song, minutes: 10)], at: Self.monday, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempo: .song(atBPM: 92), keyShiftSemitones: 2, in: step,
            at: Self.monday)
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 0)

        // Act
        let coldRuns = try journal.coldRuns(for: sam, in: Self.week, calendar: Self.calendar)

        // Assert
        #expect(
            coldRuns[songA] == [
                ColdRunPoint(
                    day: Self.monday, bpm: 92, isClean: true, guitar: .heard, keyShifted: true)
            ])
    }

    @Test func aDayWhoseColdRunWasOverALoopIsKeptApart() async throws {
        // Arrange: Monday, the whole song's cold run; Tuesday, the chorus's
        // alone; Wednesday, a plain loop's
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, song: songA, at: Self.monday, reps: [], coldRun: 70)
        for (day, covering) in [
            (1.0, RepCoverage.section(id: chorusID, name: "Chorus")), (2.0, RepCoverage.loop),
        ] {
            let session = try journal.startSession(
                for: sam, song: songA, steps: [(.song, 10)],
                at: Self.monday + day * 86_400, calendar: Self.calendar)
            let step = try #require(session.orderedSteps.first)
            try journal.recordRep(
                clean: true, coldRun: true, tempo: .song(atBPM: 80), covering: covering, in: step,
                at: Self.monday + day * 86_400)
            try journal.finish(session, at: Self.monday + day * 86_400 + 600, pausedSeconds: 0)
        }

        // Act
        let read = try await journal.tempoHistory(
            of: sam, before: Self.week.end, inARow: 5, calendar: Self.calendar)

        // Assert
        #expect(read.coldRunsOverALoop[songA] == [Self.monday + 86_400, Self.monday + 2 * 86_400])
    }

    @Test func aSessionStillUnderWayHoldsItsTempoOnItsLine() throws {
        // Arrange: a session not yet finished, five clean of the chorus at
        // 84 after five of the whole song at 80
        let journal = try songsJournal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: Self.monday, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        let coverings =
            Array(repeating: RepCoverage.wholeSong, count: 5)
            + Array(repeating: RepCoverage.section(id: chorusID, name: "Chorus"), count: 5)
        for (index, covering) in coverings.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: covering == .wholeSong ? 80 : 84),
                covering: covering, in: step, at: Self.monday + Double(index))
        }

        // Act
        let held = journal.heldTempoLines(of: [session], inARow: 5, calendar: Self.calendar)

        // Assert: each line its own, and none for a line not played
        #expect(
            held.days(of: TempoLine(song: songA, sectionID: nil))
                == [DayTempo(day: Self.monday, bpm: 80)])
        #expect(
            held.days(of: TempoLine(song: songA, sectionID: chorusID))
                == [DayTempo(day: Self.monday, bpm: 84)])
        #expect(held.days(of: TempoLine(song: songA, sectionID: verseID)).isEmpty)
    }
}
