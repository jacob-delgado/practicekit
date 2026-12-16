import Foundation
import Journal
import Testing

@MainActor
struct JournalArchiveTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// A journal with one of everything, each with every field it can have.
    private static func fullJournal() throws -> Journal {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try practice(for: sam, in: journal)
        try journal.rate(session, feeling: .tooEasy, note: "Chorus is clean")
        try addTheRest(for: sam, after: session, in: journal)
        return journal
    }

    /// A finished session of one review step: its run through, rated,
    /// and a run once more.
    private static func practice(
        for sam: Person, in journal: Journal
    ) throws
        -> PracticeSession
    {
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Song",
            steps: [
                SessionStep.Plan(
                    kind: "review", minutes: 10, title: "Song", item: "song:Song")
            ],
            at: noon)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: noon)
        try journal.recordRep(
            clean: true, coldRun: true, tempoBPM: 80, guitar: .silent, keyShiftSemitones: -2,
            covering: .section(id: "chorus-id", name: "Chorus"),
            over: RepLoop(seconds: 30...45, leeway: 2), in: step, at: noon + 30)
        try journal.keepRunThrough(
            ReviewRun.Rating(
                kind: .review, part: ReviewRun.Part(id: "verse-id", name: "Verse"),
                fullSpeedBPM: 92, ending: .keptGoing,
                slippedIn: ReviewRun.Part(id: "chorus-id", name: "Chorus")),
            ofRunAt: noon + 30, in: step)
        try journal.recordRep(clean: true, coldRun: false, tempoBPM: 92, in: step, at: noon + 90)
        try journal.keepOnceMore(in: step)
        try journal.leave(step, at: noon + 590)
        try journal.finish(session, at: noon + 600, pausedSeconds: 0)
        return session
    }

    /// The rest of a journal with one of everything: what isn't a session.
    private static func addTheRest(
        for sam: Person, after session: PracticeSession, in journal: Journal
    ) throws {
        try journal.addGoal(
            "Verse at 92", kind: .tempo, target: 92, item: "song:Song", source: .person, for: sam,
            on: noon, by: noon + 3 * 86_400)
        try journal.setStatus(.ableToPlay, of: "Song", for: sam, at: noon)
        try journal.recordPlay(of: "Song", for: sam, from: noon, seconds: 120)
        try journal.pass("one", of: "9-minorPentatonic-1", allParts: ["one"], for: sam, at: noon)
        try journal.recordColdRun(
            of: "9-minorPentatonic-1", clean: true, for: sam, at: noon + 86_400)
        try journal.recordSlip(
            of: "0-majorPentatonic-1", relearning: "two", for: sam, at: noon + 2 * 86_400)
        try journal.recordChanges(20, of: "G→D", in: "Song", for: sam, at: noon)
        try journal.rateLesson(on: noon, for: sam, feeling: .aboutRight, note: "Bends")
        try journal.setOnlineLookups(coverArt: true, lyrics: false, for: sam, at: noon)
        try journal.markTheoryLessonDone("intervals", for: sam, at: noon)
        try journal.recordHelpShown("Stuck", in: session, for: sam, at: noon)
        try journal.recordHelpTaken("Slow down.", in: session, for: sam, at: noon)
        try journal.rate(song: "Song", in: session, for: sam, feeling: .aboutRight)
        try journal.end(
            session, as: .finished, at: noon + 600, pausedSeconds: 0, stepSeconds: [610])
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: noon)
        if let quiz = try journal.startQuiz(for: sam, at: noon) {
            try journal.record(
                QuizAnswer(
                    personID: sam.id, day: quiz.day, order: 0, questionID: "keys.scale.G",
                    topic: "keysAndScales", rank: 1, outcome: "right", choice: "G A B C D E F♯",
                    seconds: 9))
            try journal.endQuiz(quiz, early: false, at: noon + 60)
        }
        try journal.setSongs(
            ["Song", "Song"], of: try journal.addSetlist(named: "Gig", for: sam, at: noon))
        try receiveReplies(for: sam, on: session, in: journal)
    }

    /// A reviewer's comments on a session and on the report's days, a
    /// suggested mark and goal taken in, and an item a later reply took
    /// back.
    private static func receiveReplies(
        for sam: Person, on session: PracticeSession, in journal: Journal
    ) throws {
        let onTheSession = ReportComment(
            id: UUID(), personID: sam.id, author: "Ms. Lee", text: "Even tone", receivedAt: noon)
        onTheSession.sessionID = session.id
        onTheSession.day = noon
        try journal.receive(onTheSession, sentAt: noon)
        try journal.receive(
            ReportComment(
                id: UUID(), personID: sam.id, author: "Ms. Lee", text: "A good week",
                receivedAt: noon),
            sentAt: noon, about: DateInterval(start: noon - 6 * 86_400, end: noon))
        let mark = ReportSuggestion(id: UUID(), personID: sam.id, author: "Ms. Lee", kind: .status)
        mark.songPath = "Song"
        mark.status = SongProgress.Status.ableToPlay.rawValue
        try journal.receive(mark, sentAt: noon)
        let goal = ReportSuggestion(id: UUID(), personID: sam.id, author: "Ms. Lee", kind: .goal)
        goal.text = "Chorus at 100"
        goal.day = noon + 86_400
        try journal.receive(
            goal, sentAt: noon,
            target: SuggestedGoalTarget(
                suggestionID: goal.id, personID: sam.id, kind: .tempo, value: 100,
                item: "song:Song"))
        try journal.takeBack(UUID(), sentAt: noon + 86_400, for: sam.id)
    }

    /// The archive's records as JSON, each kind's in one order: a fetch
    /// returns them in none.
    private static func sorted(_ archive: JournalArchive) throws -> [String: [String]] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let json = try #require(
            try JSONSerialization.jsonObject(with: encoder.encode(archive)) as? [String: Any])
        return try json.mapValues { value in
            let records = value as? [Any] ?? [value]
            return try records.map { record in
                try #require(
                    String(
                        bytes: try JSONSerialization.data(
                            withJSONObject: record, options: [.sortedKeys, .fragmentsAllowed]),
                        encoding: .utf8))
            }
            .sorted()
        }
    }

    @Test func aBackupRestoredIntoAnEmptyJournalHoldsEverything() throws {
        // Arrange
        let original = try Self.fullJournal().archive()
        let file = try JSONEncoder().encode(original)

        // Act: through JSON, into a new journal
        let decoded = try JSONDecoder().decode(JournalArchive.self, from: file)
        let restored = try Journal(url: nil)
        let added = try restored.restore(decoded).records

        // Assert: the same records, one of each kind or more (finishing the
        // session keeps how it ended, reviewing a card keeps the answer,
        // passing a part keeps when, a rep with the guitar off and Key down
        // over a section's loop says all four, a run through says how it
        // ended, a song able to play says since when, a slip which part
        // goes back, and a reviewer's two comments, two suggestions and
        // take-back each say when they were sent)
        #expect(added == original.recordCount)
        #expect(original.recordCount == 35)
        #expect(try Self.sorted(restored.archive()) == Self.sorted(original))
    }

    /// A property left out of an explicit `CodingKeys` compiles, and is
    /// never written: a backup would lack it without a word. Every field of
    /// a full journal's archive, each record's too, is in its JSON.
    @Test func aFullJournalsArchiveWritesEveryField() throws {
        // Arrange
        let archive = try Self.fullJournal().archive()

        // Act
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(archive))

        // Assert
        #expect(Encoded.fieldsLeftOut(of: archive, from: json) == [])
    }

    @Test func restoringTwiceAddsNothing() throws {
        // Arrange
        let journal = try Self.fullJournal()
        let archive = try journal.archive()

        // Act
        let added = try journal.restore(archive).records

        // Assert
        #expect(added == 0)
        #expect(try journal.archive().recordCount == archive.recordCount)
    }

    @Test func aBackupFromANewerAppIsRefused() throws {
        // Arrange
        var archive = JournalArchive()
        archive.version = JournalArchive.currentVersion + 1

        // Act & Assert
        #expect(throws: Journal.RestoreFailure.newerVersion(archive.version)) {
            try Journal(url: nil).restore(archive)
        }
    }
}
