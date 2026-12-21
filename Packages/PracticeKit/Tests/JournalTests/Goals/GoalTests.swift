import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// Song A's verse, as the journal keeps it.
private let verse = SongSection(name: "Verse", start: 0, end: 30)

/// A goal: the days it is on Today, its number, and the one item whose
/// reps count toward it.
@MainActor
struct GoalTests {
    /// A journal that knows Song A and its verse.
    private static func journal() throws -> Journal {
        let journal = try Journal.inMemory(knowing: songA)
        try journal.section(verse, of: songA)
        return journal
    }

    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A goal keeps what it aims at, its number on the item whose reps
    /// count, and words only for a goal in words: a measured goal is said
    /// from its aim, so its words never disagree with its number.
    @Test(arguments: [
        Goal.Aim.words("Relax the shoulders"), .tempo(.speed(0.8), on: .song(songA)),
        .tempo(.speed(0.75), on: .section(id: verse.id)),
        .streak(count: 5, on: .section(id: verse.id)),
        .streak(count: 5, on: .scale(id: "a-minor-1")), .tempo(.bpm(90), on: .change(id: "g-d")),
        .tempo(.bpm(70), on: .scale(id: "a-minor-1")), .minutes(20),
    ])
    func aGoalKeepsItsAim(aim: Goal.Aim) throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.addGoal(
            aim, source: .person, for: sam, on: Self.monday, calendar: Self.calendar)

        // Assert
        let goal = try #require(
            try journal.goals(for: sam, on: Self.monday, calendar: Self.calendar).first)
        #expect(goal.aim == aim)
        #expect(goal.kind == aim.kind)
        #expect(try journal.invariantViolations().map(\.rule) == [])
    }

    /// Every measured goal reads one way, its item named as the caller
    /// names it, a song's speed as a BPM at its tempo now, and a goal in
    /// words as its words.
    @Test(arguments: [
        (Goal.Aim.words("Relax the shoulders"), "Relax the shoulders"),
        (.tempo(.speed(0.8), on: .song(songA)), "Song A: 5 clean in a row at 80 BPM"),
        (.tempo(.bpm(90), on: .change(id: "g-d")), "G to D: 5 clean in a row at 90 BPM"),
        (
            .streak(count: 8, on: .section(id: verse.id)),
            "Song A, Verse: 8 clean in a row"
        ),
        (.minutes(20), "20 minutes of practice"),
    ])
    func aGoalIsSaidFromItsAim(aim: Goal.Aim, said: String) {
        // Arrange
        let names: [PracticeItem: String] = [
            .song(songA): "Song A", .section(id: verse.id): "Song A, Verse",
            .change(id: "g-d"): "G to D",
        ]

        // Act
        let words = aim.said(
            cleanInARow: 5, naming: { names[$0] ?? "" }, tempo: { _ in SongTempo(foundBPM: 100) })

        // Assert
        #expect(words == said)
    }

    /// A song's tempo goal reads as a BPM once the song has a tempo, and
    /// as its share of full speed until then.
    @Test(arguments: [(SongTempo(foundBPM: 120), "96 BPM"), (SongTempo(), "80% of full speed")])
    func aSongsTempoGoalReadsAtTheSongsTempoNow(tempo: SongTempo, at: String) {
        // Arrange
        let aim = Goal.Aim.tempo(.speed(0.8), on: .song(songA))

        // Act
        let words = aim.said(cleanInARow: 5, naming: { _ in "Song A" }, tempo: { _ in tempo })

        // Assert
        #expect(words == "Song A: 5 clean in a row at " + at)
    }

    /// A song's or part's tempo goal is a share of full speed, and a
    /// scale's or change's a metronome's BPM: the other kind is refused.
    @Test(arguments: [
        Goal.Aim.tempo(.bpm(80), on: .song(songA)),
        .tempo(.bpm(80), on: .section(id: verse.id)),
        .tempo(.speed(0.8), on: .scale(id: "a-minor-1")),
        .tempo(.speed(0.8), on: .change(id: "g-d")),
    ])
    func aTempoOfTheWrongKindForItsItemIsRefused(aim: Goal.Aim) throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert
        #expect(throws: Journal.Failure.wrongKindOfTempo) {
            try journal.addGoal(aim, source: .person, for: sam, on: Self.monday)
        }
        #expect(try journal.goals(for: sam, on: Self.monday).isEmpty)
    }

    /// New history names only a song listed, ready: a goal on a song in
    /// the Trash, or on a part of it, is refused alike.
    @Test(arguments: [
        Goal.Aim.streak(count: 5, on: .song(songA)), .streak(count: 5, on: .section(id: verse.id)),
    ])
    func aGoalOnASongInTheTrashOrItsPartIsRefused(aim: Goal.Aim) throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.moveToTrash(songA, to: URL(filePath: "/Trash/Song A"))

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.addGoal(aim, source: .person, for: sam, on: Self.monday)
        }
        #expect(try journal.goals(for: sam, on: Self.monday).isEmpty)
    }

    @Test func aGoalIsOnTheDayItWasAddedOnAlone() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let goal = try journal.addGoal(
            .words("Verse"), source: .person, for: sam, on: Self.monday + 100,
            calendar: Self.calendar)

        // Assert
        #expect(goal.day == DayNumber(Self.monday, in: Self.calendar))
        #expect(goal.dueBy == nil)
        let shown = try [-1.0, 0, 1].map {
            try journal.goals(for: sam, on: Self.monday + $0 * Self.day, calendar: Self.calendar)
                .count
        }
        #expect(shown == [0, 1, 0])
    }

    @Test func aTeachersGoalRunsEveryDayUntilItsDueDay() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let wednesday = Self.monday + 2 * Self.day

        // Act
        let goal = try journal.addGoal(
            .words("Verse by heart"), source: .teacher, for: sam, on: Self.monday,
            by: wednesday, calendar: Self.calendar)

        // Assert: from Monday to Wednesday, both included
        #expect(goal.dueBy == DayNumber(wednesday, in: Self.calendar))
        let shown = try (-1...3).map {
            try journal.goals(
                for: sam, on: Self.monday + Double($0) * Self.day, calendar: Self.calendar
            ).count
        }
        #expect(shown == [0, 1, 1, 1, 0])
    }

    @Test func aDueDayNoLaterThanItsDayLeavesOneDay() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: due the day before it was taken in
        let goal = try journal.addGoal(
            .words("Verse by heart"), source: .teacher, for: sam, on: Self.monday,
            by: Self.monday - Self.day, calendar: Self.calendar)

        // Assert
        #expect(goal.dueBy == nil)
        #expect(
            try journal.goals(for: sam, on: Self.monday, calendar: Self.calendar).map(\.id)
                == [goal.id])
    }

    @Test func goalsBelongToTheirDayAndPerson() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.addGoal(
            .tempo(.speed(0.8), on: .song(songA)), source: .teacher, for: sam,
            on: Self.monday + 100, calendar: Self.calendar)
        try journal.addGoal(
            .words("Chorus"), source: .person, for: sam, on: Self.monday + 90_000,
            calendar: Self.calendar)
        try journal.addGoal(
            .words("Scales"), source: .person, for: alex, on: Self.monday,
            calendar: Self.calendar)

        // Act
        let today = try journal.goals(for: sam, on: Self.monday + 5_000, calendar: Self.calendar)

        // Assert
        #expect(today.map(\.aim) == [.tempo(.speed(0.8), on: .song(songA))])
        #expect(today.first?.source == .teacher)
    }

    @Test func goalsAreCheckedOffAndRemoved() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let keep = try journal.addGoal(
            .words("Verse"), source: .person, for: sam, on: Self.monday,
            calendar: Self.calendar)
        let drop = try journal.addGoal(
            .words("Solo"), source: .person, for: sam, on: Self.monday, calendar: Self.calendar
        )

        // Act
        try journal.setDone(keep, true)
        try journal.remove(drop)

        // Assert
        let left = try journal.goals(for: sam, on: Self.monday, calendar: Self.calendar)
        #expect(left.map(\.aim) == [.words("Verse")])
        #expect(left.first?.isDone == true)
    }

    @Test func removingAPersonRemovesTheirGoalsAlone() async throws {
        // Arrange: a goal on a song each, and Sam's teacher's in words
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            try journal.addGoal(
                .streak(count: 5, on: .song(songA)), source: .person, for: person,
                on: Self.monday, calendar: Self.calendar)
        }
        try journal.addGoal(
            .words("Verse by heart"), source: .teacher, for: sam, on: Self.monday,
            by: Self.monday + 7 * Self.day, calendar: Self.calendar)

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex's alone is left
        #expect(try journal.rowCounts()["Goal"] == 1)
        #expect(
            try journal.goals(for: alex, on: Self.monday, calendar: Self.calendar).map(\.aim.item)
                == [.song(songA)])
    }
}
