import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing
import Theory

/// Removing a person: hidden at once, then everything of theirs deleted a
/// kind or a range at a time, and the person last; resumed when the
/// journal opens again.
@MainActor
struct PersonRemovalTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let song = SongID()
    /// The song's verse, which history names.
    private static let verse = SongSection(name: "Verse", start: 0, end: 30)

    /// One row of every model a person owns, for `person`, played at
    /// `date`.
    private static func practice(
        in journal: Journal, for person: Person, at date: Date = monday
    ) throws {
        try practiceSession(in: journal, for: person, at: date)
        try journal.addGoal(.words("Verse by heart"), source: .person, for: person, on: date)
        try journal.recordPlay(of: song, for: person, from: date, seconds: 60)
        let quiz = try #require(try journal.startQuiz(for: person, at: date))
        try journal.record(
            QuizDay.Answer(
                order: 0, questionID: "q", topic: "fretboard", rank: 1, outcome: .right,
                choice: "G", seconds: 5),
            in: quiz)
        try journal.endQuiz(quiz, early: false, at: date + 60)
        try journal.recordChanges(20, of: "G-C", in: song, for: person, at: date)
        try journal.setLessonDay(true, on: date, for: person)
        try journal.review(card: "card", wasRight: true, box: 2, for: person, at: date)
        try journal.pass("one", of: "Am-1", allParts: ["one"], for: person, at: date)
        try journal.recordColdRun(of: "Am-1", clean: true, for: person, at: date + 86_400)
        let setlist = try journal.addSetlist(named: "Gig", for: person, at: date)
        try journal.setSongs([song], of: setlist)
        try journal.setStatus(.workingOn, of: song, for: person, at: date)
        try journal.markTheoryLessonDone("keys.notes", for: person, at: date)
        try receiveReplies(in: journal, for: person, at: date)
        var setup = SongSettings()
        setup.strips[.other] = StemSettings()
        try journal.setSongSettings(setup, of: song, for: person, at: date)
        try journal.setChordShapes(["G": "G-open"], of: song, for: person)
        try journal.setRig(.rigB, of: verse.id, ofSong: song, for: person)
        try journal.setTabPart(1, ofTab: UUID(), of: song, for: person)
        try journal.addTake(
            TakeFacts(sourceStartStemFrame: 0, speed: 1, recordedAt: date), of: song,
            recordedBy: person)
    }

    /// A session of a step on the song's verse, a review step and a
    /// scale step, each with what it works on, the first two with a rep,
    /// the review's rated, and help shown and taken.
    private static func practiceSession(
        in journal: Journal, for person: Person, at date: Date
    ) throws {
        try journal.setSections(SongSections([verse]), of: song)
        try journal.setProgression([Chord(root: PitchClass(7), quality: .major)], of: song)
        try journal.keepFoundChords(
            [ChordTimeline.Change(time: 0, chord: Chord(root: PitchClass(7), quality: .major))],
            of: song, at: date)
        try journal.keepLyrics(SongLyrics(lines: [.init(time: 0, text: "First line")]), of: song)
        let session = try journal.startSession(
            for: person, song: song,
            steps: [
                SessionStep.Plan(
                    step: .song, minutes: 10, item: .section(id: verse.id)),
                SessionStep.Plan(step: .review, minutes: 5, item: .song(song)),
                SessionStep.Plan(step: .scale, minutes: 5, item: .scale(id: "Am-1")),
            ],
            at: date)
        let steps = session.orderedSteps
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90),
            covering: .section(id: verse.id, name: verse.name), in: steps[0], at: date)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: steps[1], at: date + 300)
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: date + 300, in: steps[1])
        try journal.recordHelpShown(.stuck, in: session, at: date + 60)
        try journal.recordHelpTaken(.slowDownBy, slowDownShare: 0.05, in: session, at: date + 61)
        try journal.finish(session, at: date + 600, pausedSeconds: 0)
    }

    /// A comment and a suggestion of a reviewer's reply, and an item one
    /// took back.
    private static func receiveReplies(
        in journal: Journal, for person: Person, at date: Date
    ) throws {
        try journal.receive(
            ReportComment.Incoming(
                replyItemID: UUID(), author: "Ms. Lee", text: "Nice",
                subject: .day(DayNumber(date, in: .current))),
            for: person, sentAt: date)
        try journal.receive(
            ReportSuggestion.Incoming(
                replyItemID: UUID(), author: "Ms. Lee", proposal: .status(.ableToPlay, of: song)),
            for: person, sentAt: date)
        try journal.takeBack(UUID(), sentAt: date, for: person)
    }

    /// The models whose rows are a person's own.
    private static let peoplesModels = Set(Journal.schema.entities.map(\.name)).subtracting([
        "Person", "RemovedPerson", "SongRecord", "SectionRecord", "SongChord", "TimelineChord",
        "LyricLine",
    ])

    /// How many rows of each model a person owns the journal holds.
    private static func peoplesRows(in journal: Journal) throws -> [String: Int] {
        try journal.rowCounts().filter { peoplesModels.contains($0.key) }
    }

    @Test func beginningARemovalHidesThePersonAtOnce() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.beginRemoving(sam)

        // Assert: gone from the people, though not yet from the store
        #expect(try journal.people().map(\.name) == ["Alex"])
        #expect(try journal.rowCounts()["Person"] == 2)
    }

    @Test func theLastPersonLeftCannotBeRemoved() throws {
        // Arrange: Sam being removed
        let journal = try Journal.inMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.lastPerson) { try journal.beginRemoving(alex) }
        #expect(try journal.people().map(\.name) == ["Alex"])
    }

    @Test func aRemovalDeletesEverythingOfThePersonsAndThenThem() async throws {
        // Arrange: Sam and Alex each with a row of every model a person owns
        let journal = try Journal.inMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try Self.practice(in: journal, for: sam)
        try Self.practice(in: journal, for: alex)
        let before = try journal.rowCounts()

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex's alone are left, every song's record, its sections
        // and chords, and the record of Sam's removal, and the journal holds
        // together
        let after = try journal.rowCounts()
        #expect(before.filter { $0.value == 0 }.keys.sorted() == ["RemovedPerson"])
        #expect(
            try Self.peoplesRows(in: journal)
                == before.filter { Self.peoplesModels.contains($0.key) }.mapValues { $0 / 2 })
        #expect(after["SongRecord"] == before["SongRecord"])
        #expect(after["SectionRecord"] == before["SectionRecord"])
        #expect(after["SongChord"] == before["SongChord"])
        #expect(after["TimelineChord"] == before["TimelineChord"])
        #expect(after["LyricLine"] == before["LyricLine"])
        #expect(after["Person"] == 1)
        #expect(after["RemovedPerson"] == 1)
        #expect(try journal.people().map(\.name) == ["Alex"])
        let violations = try journal.invariantViolations()
        #expect(violations == [])
    }

    /// The end state alone: the statement on the person alone takes what
    /// the ranges miss, so this shows a removal ends, all gone, with rows
    /// a clock set wrong dated decades apart, not that the ranges reach
    /// them.
    @Test func rowsDatedLongAgoAndAheadAreGoneOnceTheRemovalEnds() async throws {
        // Arrange: Sam's sessions in 1990 and 2100, a clock set wrong
        let journal = try Journal.inMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        for date in [
            Date(timeIntervalSince1970: 631_152_000), Date(timeIntervalSince1970: 4_102_444_800),
        ] {
            try Self.practice(in: journal, for: sam, at: date)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        #expect(try Self.peoplesRows(in: journal).values.allSatisfy { $0 == 0 })
        #expect(try journal.rowCounts()["Person"] == 1)
    }

    @Test func aRowForSomeoneBeingRemovedIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert: Sam's refused, Alex's kept
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.addGoal(.words("Verse"), source: .person, for: sam, on: Self.monday)
        }
        try journal.addGoal(.words("Verse"), source: .person, for: alex, on: Self.monday)
        #expect(try journal.rowCounts()["Goal"] == 1)
    }

    @Test func aRemovalUnderwayGoesOnWhenTheJournalOpensAgain() async throws {
        // Arrange: Sam's removal begun, and the journal closed before it ran
        let folder = try TemporaryFolder()
        do {
            let journal = try Journal(storage: .folder(folder.journal))
            try journal.know(Self.song)
            let sam = try journal.addPerson(named: "Sam", role: .student)
            try journal.addPerson(named: "Alex", role: .student)
            try Self.practice(in: journal, for: sam)
            try journal.beginRemoving(sam)
        }
        let reopened = try Journal(storage: .folder(folder.journal))

        // Act
        try await reopened.continueRemoval()

        // Assert
        #expect(try reopened.people().map(\.name) == ["Alex"])
        #expect(try Self.peoplesRows(in: reopened).values.allSatisfy { $0 == 0 })
        #expect(try reopened.rowCounts()["Person"] == 1)
    }
}
