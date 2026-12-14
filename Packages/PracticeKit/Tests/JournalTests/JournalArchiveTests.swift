import Foundation
import Journal
import Testing

@MainActor
struct JournalArchiveTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// A journal with one of everything.
    private static func fullJournal() throws -> Journal {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Song", steps: [("song", 10)], at: noon)
        let step = try #require(session.orderedSteps.first)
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
        try journal.finish(session, at: noon + 600, pausedSeconds: 0)
        try journal.rate(session, feeling: .tooEasy, note: "Chorus is clean")
        try journal.addGoal("Verse", kind: .text, source: .person, for: sam, on: noon)
        try journal.setStatus(.ableToPlay, of: "Song", for: sam, at: noon)
        try journal.recordPlay(of: "Song", for: sam, from: noon, seconds: 120)
        try journal.pass("one", of: "9-minorPentatonic-1", allParts: ["one"], for: sam, at: noon)
        try journal.recordColdRun(
            of: "9-minorPentatonic-1", clean: true, for: sam, at: noon + 86_400)
        try journal.recordChanges(20, of: "G→D", in: "Song", for: sam, at: noon)
        try journal.setLessonDay(true, on: noon, for: sam)
        try journal.recordHelpShown("Stuck", in: session, for: sam, at: noon)
        try journal.recordHelpTaken("Slow down.", in: session, for: sam, at: noon)
        try journal.rate(song: "Song", in: session, for: sam, feeling: .aboutRight)
        try journal.recordStepTimes([610], of: session, for: sam)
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
        try receiveReplies(for: sam, in: journal)
        return journal
    }

    /// A reviewer's comment and suggested mark taken in, and an item a
    /// later reply took back.
    private static func receiveReplies(for sam: Person, in journal: Journal) throws {
        try journal.receive(
            ReportComment(
                id: UUID(), personID: sam.id, author: "Ms. Lee", text: "Even tone",
                receivedAt: noon),
            sentAt: noon)
        let mark = ReportSuggestion(id: UUID(), personID: sam.id, author: "Ms. Lee", kind: .status)
        mark.songPath = "Song"
        mark.status = SongProgress.Status.ableToPlay.rawValue
        try journal.receive(mark, sentAt: noon)
        try journal.takeBack(UUID(), sentAt: noon + 86_400, for: sam.id)
    }

    private static func sorted(_ archive: JournalArchive) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }

    @Test func aBackupRestoredIntoAnEmptyJournalHoldsEverything() throws {
        // Arrange
        let original = try Self.fullJournal().archive()
        let file = try JSONEncoder().encode(original)

        // Act: through JSON, into a new journal
        let decoded = try JSONDecoder().decode(JournalArchive.self, from: file)
        let restored = try Journal(url: nil)
        let added = try restored.restore(decoded).records

        // Assert: the same records, one of each kind (finishing the session
        // keeps how it ended, reviewing a card keeps the answer, passing a
        // part keeps when, a rep with the guitar off and Key down over a
        // section's loop says all four, a run through says how it ended,
        // a song able to play says since when, and a reviewer's comment,
        // mark and take-back each say when they were sent)
        #expect(added == original.recordCount)
        #expect(original.recordCount == 29)
        #expect(try Self.sorted(restored.archive()) == Self.sorted(original))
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
