import Foundation
@_spi(JournalInvariants) import Journal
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

@MainActor
struct BlockWeeksTests {
    /// A journal that knows Song A, with its verse and chorus, and Song B.
    private static func journal() throws -> Journal {
        let journal = try Journal.inMemory(knowing: songA, songB)
        try journal.setSections(SongSections([verse, chorus]), of: songA)
        return journal
    }

    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.

    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)
    private static let day = 86_400.0

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A finished session on `song` at `date`, its one step of `kind`
    /// played all `minutes` of it, with `reps` clean reps at `bpm`, cold
    /// runs if `coldRun`, its step paced as `stepSeconds` says (all its
    /// minutes by default, as a finished step is).
    private static func practice(
        _ journal: Journal, _ person: Person, at date: Date, minutes: Double, bpm: Int? = nil,
        reps: Int = 5, kind: MethodStep = .song, song: SongID = songA, coldRun: Bool = false,
        stepSeconds: [Double?]? = nil
    ) throws {
        let session = try journal.startSession(
            for: person, song: song, steps: [(kind, 10)], at: date, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: date)
        if let bpm {
            for rep in 0..<reps {
                try journal.recordRep(
                    clean: true, coldRun: coldRun, tempo: .played(atBPM: bpm, in: step), in: step,
                    at: date + Double(rep + 1))
            }
        }
        try journal.leave(step, at: date + minutes * 60)
        try journal.end(
            session, as: .finished, at: date + minutes * 60,
            measured: .init(
                pausedSeconds: 0, tuningSeconds: kind == .tune ? minutes * 60 : 0,
                stepSeconds: stepSeconds ?? [minutes * 60]))
    }

    @Test func eachWeekOfTheBlockCountsItsDaysAndKeepsItsBestTempo() async throws {
        // Arrange: week 1 has a full day at 80 and a short day at 90, five
        // clean in a row each; week 2 has five full days, meeting a
        // five-day goal
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.monday + 3_600, minutes: 20, bpm: 80)
        try Self.practice(journal, sam, at: Self.monday + Self.day + 3_600, minutes: 5, bpm: 90)
        for offset in 7..<12 {
            try Self.practice(
                journal, sam, at: Self.monday + Double(offset) * Self.day + 3_600, minutes: 15)
        }

        // Act: in week 2
        let weeks = try await journal.blockWeeks(
            for: sam, at: Self.monday + 9 * Self.day, blockWeeks: 12, goalDays: 5, inARow: 5,
            calendar: Self.calendar)

        // Assert: twelve weeks from the block's start; the rest empty
        #expect(weeks.count == 12)
        #expect(
            weeks[0]
                == BlockWeek(
                    number: 1, start: Self.monday, fullDays: 1, shortDays: 1,
                    practicedScales: false,
                    songs: [songA: SongWeek(seconds: 25 * 60, heldBPM: 90, fullSpeedBPM: 100)],
                    metGoal: false))
        #expect(
            weeks[1]
                == BlockWeek(
                    number: 2, start: Self.monday + 7 * Self.day, fullDays: 5, shortDays: 0,
                    practicedScales: false,
                    songs: [songA: SongWeek(seconds: 75 * 60, heldBPM: nil, fullSpeedBPM: 100)],
                    metGoal: true))
        #expect(weeks[2].fullDays == 0 && weeks[2].songs.isEmpty && !weeks[2].metGoal)
    }

    @Test func aWeeksScalesAndSongAreKeptApart() async throws {
        // Arrange: in one week ten minutes each of a warm-up at 100, a scale
        // at 80, the song at 92 and with eyes closed at 94, and a review of
        // an older song at 120
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let reps: [(MethodStep, Int)] = [
            (.warmUp, 100), (.scale, 80), (.song, 92), (.eyesClosed, 94), (.review, 120),
        ]
        for (offset, rep) in reps.enumerated() {
            try Self.practice(
                journal, sam, at: Self.monday + Double(offset) * 3_600, minutes: 10, bpm: rep.1,
                kind: rep.0)
        }

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.monday + Self.day, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: the scale practiced; the song's own steps only, not the
        // warm-up's, the scale's or the review's
        #expect(week.practicedScales)
        #expect(week.songs == [songA: SongWeek(seconds: 20 * 60, heldBPM: 94, fullSpeedBPM: 100)])
    }

    @Test func aScaleStepNeverReachedIsntAScaleWorkedOn() async throws {
        // Arrange: a warm-up and a scale planned, stopped in the warm-up
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.warmUp, 5), (.scale, 5)],
            at: Self.monday, calendar: Self.calendar)
        let warmUp = try #require(session.orderedSteps.first)
        try journal.enter(warmUp, at: Self.monday)
        try journal.finish(session, at: Self.monday + 120, pausedSeconds: 0)

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.monday + Self.day, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert
        #expect(!week.practicedScales)
    }

    @Test func eachSongKeepsItsOwnTempoForFiveCleanInARow() async throws {
        // Arrange: Song A's cold run at 95, then five clean at 80; Song B
        // five clean at 70, and four at 90
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, at: Self.monday, minutes: 10, bpm: 95, reps: 1, coldRun: true)
        try Self.practice(journal, sam, at: Self.monday + 3_600, minutes: 10, bpm: 80)
        try Self.practice(
            journal, sam, at: Self.monday + 7_200, minutes: 10, bpm: 70, song: songB)
        try Self.practice(
            journal, sam, at: Self.monday + 10_800, minutes: 10, bpm: 90, reps: 4,
            song: songB)

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: the cold run's time counted, its tempo not; four in a row
        // hold no tempo
        #expect(
            week.songs == [
                songA: SongWeek(seconds: 20 * 60, heldBPM: 80, fullSpeedBPM: 100),
                songB: SongWeek(seconds: 20 * 60, heldBPM: 70, fullSpeedBPM: 100),
            ])
    }

    @Test func oneFastRunIsntTheWeeksTempo() async throws {
        // Arrange: one clean run at 100, then four at 80
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: Self.monday, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        for (offset, bpm) in [100, 80, 80, 80, 80].enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm), in: step,
                at: Self.monday + Double(offset + 1) * 60)
        }
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 0)

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: held at the slowest of the five
        #expect(week.songs[songA]?.heldBPM == 80)
    }

    /// A week's song reads against the song's full speed in the journal
    /// now, a gone song's too: a correction reads the week anew.
    @Test func theWeeksSongReadsAgainstItsFullSpeedNow() async throws {
        // Arrange: held at 80 of 100, then the tempo confirmed at half
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.monday, minutes: 10, bpm: 80)
        try journal.confirmTempo(50, ofSong: songA)

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: still 80% of full speed
        #expect(week.mostPracticedSong == HeldTempo(song: songA, bpm: 40, fullSpeedBPM: 50))
    }

    @Test func aPartsCleanRunsArentTheWeeksTempo() async throws {
        // Arrange: the whole song held at 70, then its chorus alone at 95
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.monday, minutes: 10, bpm: 70)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [
                .init(
                    step: .song, minutes: 10, item: .section(id: chorus.id))
            ],
            at: Self.monday + 3_600, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: Self.monday + 3_600)
        for rep in 0..<5 {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 95),
                covering: .section(id: chorus.id, name: "Chorus"), in: step,
                at: Self.monday + 3_601 + Double(rep))
        }
        try journal.leave(step, at: Self.monday + 4_200)
        try journal.finish(session, at: Self.monday + 4_200, pausedSeconds: 0)

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: a clean chorus is not a clean song
        #expect(week.songs[songA]?.heldBPM == 70)
    }

    @Test func aWeekOfASectionAloneKeepsItsBestSection() async throws {
        // Arrange: only the chorus that week, five clean at 72, and the
        // verse five clean at 64
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (offset, part, bpm) in [(0.0, chorus, 72), (3_600.0, verse, 64)] {
            let session = try journal.startSession(
                for: sam, song: songA,
                steps: [.init(step: .song, minutes: 10, item: .section(id: part.id))],
                at: Self.monday + offset, calendar: Self.calendar)
            let step = try #require(session.orderedSteps.first)
            try journal.enter(step, at: Self.monday + offset)
            for rep in 0..<5 {
                try journal.recordRep(
                    clean: true, coldRun: false, tempo: .song(atBPM: bpm),
                    covering: .section(id: part.id, name: part.name), in: step,
                    at: Self.monday + offset + 1 + Double(rep))
            }
            try journal.leave(step, at: Self.monday + offset + 600)
            try journal.finish(session, at: Self.monday + offset + 600, pausedSeconds: 0)
        }

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: no figure for the song, the chorus as its best section
        #expect(week.songs[songA]?.heldBPM == nil)
        #expect(week.songs[songA]?.bestSection == HeldSection(name: "Chorus", bpm: 72))
    }

    @Test func lessonDaysCountAsFullDaysTowardTheGoal() async throws {
        // Arrange: three full days of practice and two lesson days in week 1
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in 0..<3 {
            try Self.practice(
                journal, sam, at: Self.monday + Double(offset) * Self.day + 3_600, minutes: 15)
        }
        for offset in 3..<5 {
            try journal.setLessonDay(
                true, on: Self.monday + Double(offset) * Self.day, for: sam,
                calendar: Self.calendar)
        }

        // Act
        let weeks = try await journal.blockWeeks(
            for: sam, at: Self.monday + 5 * Self.day, blockWeeks: 12, goalDays: 5, inARow: 5,
            calendar: Self.calendar)

        // Assert
        #expect(weeks.first?.fullDays == 5 && weeks.first?.shortDays == 0)
        #expect(weeks.first?.metGoal == true)
    }

    @Test func thereIsNoBlockBeforeTheFirstSession() async throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert
        #expect(
            try await journal.blockWeeks(
                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).isEmpty)
    }
}

/// A song's time in a week: only what its steps were paced, pauses left
/// out.
extension BlockWeeksTests {
    @Test func aSongsTimeIsTheTimeInItsStepsPausesLeftOut() async throws {
        // Arrange: Song A's step open half an hour, 25 minutes of it paused
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, at: Self.monday + 3_600, minutes: 30, bpm: 80, stepSeconds: [300])

        // Act
        let weeks = try await journal.blockWeeks(
            for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
            calendar: Self.calendar)

        // Assert: the five minutes played, not the half hour open
        #expect(weeks.first?.songs[songA]?.seconds == 300)
    }

    /// A step's span is only an upper bound on its time: a Stop asked
    /// while paused ends the session as of when it was asked, so the
    /// whole pause falls inside it.
    @Test func aSongStepStoppedAfterALongPauseAddsNoTimeToItsWeek() async throws {
        // Arrange: Song A 40 seconds in, paused overnight, then stopped,
        // its step unpaced; then Song B, its ten minutes paced
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let start = Self.monday + 3_600
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)], at: start, calendar: Self.calendar)
        try journal.enter(try #require(session.orderedSteps.first), at: start)
        try journal.end(
            session, as: .stopped, at: start + 36_000,
            measured: .init(pausedSeconds: 35_960, tuningSeconds: 0, stepSeconds: [nil]))
        try Self.practice(journal, sam, at: start + 39_600, minutes: 10, song: songB)

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: the ten hours open aren't Song A's practice
        #expect(week.songs[songA]?.seconds == 0)
        #expect(week.songWorkedOnLongest == songB)
    }

    /// A step entered again forgets its last leaving, so the step a
    /// crashed session was on spans to the session's end, the other
    /// steps' time with it.
    @Test func aSongStepComeBackToAsTheAppCrashedAddsNoTimeToItsWeek() async throws {
        // Arrange: the song 6 minutes, eyes closed 2, back to the song as
        // the app crashed, the session ended at the next launch
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let start = Self.monday + 3_600
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 6), (.eyesClosed, 2)], at: start,
            calendar: Self.calendar)
        let (song, eyesClosed) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(song, at: start)
        try journal.leave(song, at: start + 360)
        try journal.enter(eyesClosed, at: start + 360)
        try journal.leave(eyesClosed, at: start + 480)
        try journal.enter(song, at: start + 480)
        try journal.endUnfinishedSessions(startedBefore: start + 7_200)

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: none of it paced, so none of it counted, not 600 seconds
        // from a session of 480
        #expect(week.songs[songA]?.seconds == 0)
    }
}

/// The block read a few weeks a part, beside other long reads.
extension BlockWeeksTests {
    @Test func aBlockIsReadAFewWeeksAPartWithTheAppFreeBetween() async throws {
        // Arrange: a quarter hour on the first day of each of the block's
        // twelve weeks, and another on the last day of week 4, as a part
        // ends
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for week in 0..<12 {
            try Self.practice(
                journal, sam, at: Self.monday + Double(week * 7) * Self.day + 3_600, minutes: 15)
        }
        try Self.practice(journal, sam, at: Self.monday + 27 * Self.day + 3_600, minutes: 15)
        var turns = 0

        // Act: in week 12
        let weeks = try await journal.blockWeeks(
            for: sam, at: Self.monday + 80 * Self.day, blockWeeks: 12, goalDays: 2, inARow: 5,
            calendar: Self.calendar, between: { turns += 1 })

        // Assert: three parts, a turn between each two, and each week its
        // own days
        #expect(turns == 2)
        #expect(weeks.map(\.number) == Array(1...12))
        #expect(weeks.map(\.fullDays) == [1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1])
        #expect(
            weeks.map(\.metGoal) == [false, false, false, true] + Array(repeating: false, count: 8))
    }

    /// Sam's forty days of practice, and Alex's one, in a journal: a long
    /// history, its rules left unchecked after each save.
    private static func fortyDays() throws -> (journal: Journal, sam: Person) {
        let journal = try Journal.uncheckedInMemory(knowing: songA, songB)
        try journal.setSections(SongSections([verse, chorus]), of: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for offset in 0..<40 {
            try Self.practice(
                journal, sam, at: Self.monday + Double(offset) * Self.day + 3_600, minutes: 15,
                bpm: 80)
        }
        try Self.practice(journal, alex, at: Self.monday + 3_600, minutes: 15)
        return (journal, sam)
    }

    /// The Journal page and Progress, in two windows of one person, read
    /// at once: neither's read ends the other's.
    @Test func theJournalPageAndProgressReadAtOnce() async throws {
        // Arrange
        let (journal, sam) = try Self.fortyDays()
        let end = Self.monday + 40 * Self.day
        var page: Task<[BlockWeek], any Error>?
        var sessions = 0

        // Act: the page's read begins once Progress's has read a slice
        try await journal.readSliceBySlice(
            of: sam, in: DateInterval(start: .distantPast, end: end), calendar: Self.calendar,
            each: { sessions += $0.count },
            sessionsRead: { _ in
                guard page == nil else { return }
                page = Task {
                    try await journal.blockWeeks(
                        for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                        calendar: Self.calendar)
                }
            })
        let weeks = try await page?.value

        // Assert: each read whole
        #expect(sessions == 40)
        #expect(weeks?.count == 12)
        #expect(weeks?.prefix(6).map(\.fullDays) == [7, 7, 7, 7, 7, 5])
    }

    /// `beginRemoving` ends both of a person's reads at their next part
    /// or slice, and the removal waits for both before it deletes a row.
    @Test func aRemovalEndsTheJournalPageAndProgressReadsBeforeDeletingAnything() async throws {
        // Arrange
        let (journal, sam) = try Self.fortyDays()
        var page: Task<[BlockWeek], any Error>?
        var removal: Task<Void, any Error>?

        // Act: the page's read begins once Progress's has read a slice,
        // and Sam's removal once it has read another
        await #expect(throws: CancellationError.self) {
            try await journal.readSliceBySlice(
                of: sam, in: DateInterval(start: .distantPast, end: Self.monday + 40 * Self.day),
                calendar: Self.calendar,
                each: { _ in },
                sessionsRead: { _ in
                    guard page != nil else {
                        page = Task {
                            try await journal.blockWeeks(
                                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5,
                                inARow: 5, calendar: Self.calendar)
                        }
                        return
                    }
                    guard removal == nil else { return }
                    #expect(throws: Never.self) { try journal.beginRemoving(sam) }
                    removal = Task { try await journal.continueRemoval() }
                })
        }
        await #expect(throws: CancellationError.self) { try await page?.value }
        try await removal?.value

        // Assert: both ended, then the removal went through
        #expect(removal != nil)
        #expect(try journal.people().map(\.name) == ["Alex"])
        #expect(try journal.rowCounts()["PracticeSession"] == 1)
        let violations = try journal.invariantViolations()
        #expect(violations == [])
    }
}

/// A week's song figure, from the songs it worked on: which song it is
/// about, and its whole song's tempo or, without one, its best section's.
struct BlockWeekFigureTests {
    private static func blockWeek(songs: [SongID: SongWeek]) -> BlockWeek {
        BlockWeek(
            number: 1, start: Date(timeIntervalSince1970: 1_796_342_400), fullDays: 3,
            shortDays: 0, practicedScales: false, songs: songs, metGoal: false)
    }

    @Test func theWeeksSongIsTheOneWorkedOnLongest() {
        // Arrange: A half an hour, held at 60 of 92; B ten minutes, at 100
        // of 100
        let week = Self.blockWeek(songs: [
            songA: SongWeek(seconds: 1_800, heldBPM: 60, fullSpeedBPM: 92),
            songB: SongWeek(seconds: 600, heldBPM: 100, fullSpeedBPM: 100),
        ])

        // Act
        let song = week.mostPracticedSong

        // Assert: the song worked on, though another was played faster
        #expect(song == HeldTempo(song: songA, bpm: 60, fullSpeedBPM: 92))
    }
    @Test func theWeeksSongIsKnownWithoutAFigure() {
        // Arrange: A worked on longest, never five clean in a row
        let week = Self.blockWeek(songs: [
            songA: SongWeek(seconds: 1_800, heldBPM: nil),
            songB: SongWeek(seconds: 600, heldBPM: 100),
        ])

        // Act & Assert: what the week was about, though it has no figure
        #expect(week.songWorkedOnLongest == songA)
    }
    @Test func theWeeksSongWithoutFiveCleanInARowHasNoFigure() {
        // Arrange: A worked on longest, never five clean in a row
        let week = Self.blockWeek(songs: [
            songA: SongWeek(seconds: 1_800, heldBPM: nil, fullSpeedBPM: 92),
            songB: SongWeek(seconds: 600, heldBPM: 100, fullSpeedBPM: 100),
        ])

        // Act
        let song = week.mostPracticedSong

        // Assert: not another song's figure in its place
        #expect(song == nil)
    }
    @Test func aWeekOfSectionsAloneShowsTheBestSectionAgainstFullSpeed() {
        // Arrange: A worked on longest, only its chorus five clean in a
        // row, at 72 of 92
        let week = Self.blockWeek(songs: [
            songA: SongWeek(
                seconds: 1_800, heldBPM: nil, bestSection: HeldSection(name: "Chorus", bpm: 72),
                fullSpeedBPM: 92),
            songB: SongWeek(seconds: 600, heldBPM: 100, fullSpeedBPM: 100),
        ])

        // Act
        let section = week.sectionAlone

        // Assert
        #expect(
            section
                == SectionTempo(
                    name: "Chorus", tempo: HeldTempo(song: songA, bpm: 72, fullSpeedBPM: 92)))
    }
    @Test func aWeekWithTheWholeSongHasNoSectionFigure() {
        // Arrange: A held whole at 60, its chorus alone at 72
        let week = Self.blockWeek(songs: [
            songA: SongWeek(
                seconds: 1_800, heldBPM: 60, bestSection: HeldSection(name: "Chorus", bpm: 72),
                fullSpeedBPM: 92)
        ])

        // Act
        let section = week.sectionAlone

        // Assert: the whole song's figure stands for the week
        #expect(section == nil)
    }
    @Test(arguments: [nil, 0])
    func aMostPracticedSongWithoutAFullSpeedHasNoFigure(fullSpeed: Int?) {
        // Arrange: A the most practiced, its full speed unknown
        let week = Self.blockWeek(songs: [
            songA: SongWeek(seconds: 1_800, heldBPM: 60, fullSpeedBPM: fullSpeed),
            songB: SongWeek(seconds: 600, heldBPM: 100, fullSpeedBPM: 100),
        ])

        // Act
        let song = week.mostPracticedSong

        // Assert: not another song's figure in its place
        #expect(song == nil)
    }

    @Test(arguments: [
        (84, 92, "91%", "84 of 92 BPM"),
        (91, 92, "99%", "91 of 92 BPM"),
        (92, 92, "Full", "92 BPM, full speed"),
        (96, 92, "Full", "96 BPM, past full speed (92)"),
    ])
    func aSongsTempoIsSaidAgainstItsFullSpeed(
        bpm: Int, fullSpeed: Int, figure: String, said: String
    ) throws {
        // Arrange
        let tempo = HeldTempo(song: songA, bpm: bpm, fullSpeedBPM: fullSpeed)

        // Act
        let share = try #require(tempo.fullSpeedShare)

        // Assert: never 100% below it, nor over 100% past it
        #expect(share.figure == figure)
        #expect(tempo.said == said)
    }

    @Test(arguments: [
        (-3.0, 7), (0.5, 6), (3.5, 3), (6.5, 0), (9.0, 0),
    ])
    func aWeeksDaysToComeAreThoseAfterToday(daysIn: Double, toCome: Int) {
        // Arrange: a week from Friday, December 4, in UTC
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let friday = Date(timeIntervalSince1970: 1_796_342_400)
        let week = BlockWeek(
            number: 2, start: friday, fullDays: 0, shortDays: 0, practicedScales: false,
            songs: [:], metGoal: false)

        // Act
        let days = week.daysToCome(at: friday + daysIn * 86_400, calendar: calendar)

        // Assert: today is one of the days past, a week ahead all to come
        #expect(days == toCome)
    }
}
