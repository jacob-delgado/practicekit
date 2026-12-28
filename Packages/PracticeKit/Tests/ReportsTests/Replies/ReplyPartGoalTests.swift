import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// Basket Case, the song Sam practiced.
private let basketCase = SongID()
/// Another song titled Basket Case: a cover of it.
private let basketCaseCover = SongID()
/// Basket Case as the report names it.
private let basketCaseInReport = PracticeReport.Song(id: basketCase, name: "Basket Case")
/// The library holding Basket Case.
private let library: Set<SongID> = [basketCase]
/// Basket Case's verse.
private let verse = SongSection(name: "Verse", start: 0, end: 10)
/// Basket Case's chorus.
private let chorus = SongSection(name: "Chorus", start: 10, end: 20)

/// A reviewer's suggested goal on one part of a song, taken back into the
/// person's journal: on that part while the song has it, in the
/// reviewer's words once it hasn't.
@MainActor
struct ReplyPartGoalTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)
    private static let nextMonday = monday + 7 * 86_400

    /// A journal with Sam's session on Monday, on Basket Case, which has
    /// a verse and a chorus.
    private static func journal() throws -> (Journal, Person) {
        let journal = try Journal.inMemory(
            knowing: [basketCase: "Basket Case", basketCaseCover: "Basket Case"])
        try journal.setSections(SongSections([verse, chorus]), of: basketCase)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: basketCase, steps: [(.song, 10)], at: monday)
        try journal.finish(session, at: monday + 600, pausedSeconds: 0)
        return (journal, sam)
    }

    /// `goal`, suggested in a reply to Sam's week, taken in with the
    /// library's `songs` and accepted; the goals it leaves on its day.
    private static func accept(
        _ goal: PracticeReport.SuggestedGoal, songs: Set<SongID>
    ) throws -> [Goal] {
        let (journal, sam) = try journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: week).reply(
            by: "Ms. Lee")
        reply.suggestedGoals = [goal]
        try reply.takeIn(to: journal, songs: songs)
        for suggestion in try journal.pendingSuggestions(for: sam) {
            try journal.accept(suggestion, for: sam, at: monday)
        }
        return try journal.goals(for: sam, on: goal.day)
    }

    @Test(arguments: [
        (
            PracticeReport.SuggestedGoal.Target.tempo(
                song: basketCaseInReport, bpm: 90,
                part: .init(id: chorus.id, name: "Chorus")),
            Goal.Aim.tempo(.speed(0.9), on: .section(id: chorus.id))
        ),
        (
            .cleanStreak(
                song: basketCaseInReport, count: 10,
                part: .init(id: chorus.id, name: "Chorus")),
            .streak(count: 10, on: .section(id: chorus.id))
        ),
    ])
    func aGoalOnASectionCountsThatSectionsReps(
        target: PracticeReport.SuggestedGoal.Target, aim: Goal.Aim
    ) throws {
        // Arrange
        let goal = PracticeReport.SuggestedGoal(
            day: Self.nextMonday, target: target, cleanInARow: 5, naming: \.name)

        // Act
        let goals = try Self.accept(goal, songs: library)

        // Assert: only its reps count
        #expect(goals.map(\.aim) == [aim])
    }

    /// A goal on a part no history named, removed before the reply was
    /// opened: the journal has no such part, so it keeps the reviewer's
    /// words, and the rest of the reply comes in with it.
    @Test(arguments: [
        (
            PracticeReport.SuggestedGoal.Target.tempo(
                song: basketCaseInReport, bpm: 90, part: .init(id: chorus.id, name: "Chorus")),
            "Basket Case, Chorus: 5 clean in a row at 90 BPM"
        ),
        (
            .cleanStreak(
                song: basketCaseInReport, count: 10, part: .init(id: chorus.id, name: "Chorus")),
            "Basket Case, Chorus: 10 clean in a row"
        ),
    ])
    func aGoalOnAPartRemovedSinceComesInWords(
        target: PracticeReport.SuggestedGoal.Target, words: String
    ) throws {
        // Arrange: the chorus removed after the reviewer read it
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.suggestedGoals = [
            .init(day: Self.nextMonday, target: target, cleanInARow: 5, naming: \.name)
        ]
        reply.comments = [.init(sessionID: nil, day: nil, text: "Steady week")]
        try journal.setSections(SongSections([verse]), of: basketCase)

        // Act
        try reply.takeIn(to: journal, songs: library)

        // Assert
        #expect(try journal.pendingSuggestions(for: sam).map(\.aim) == [.words(words)])
        #expect(try journal.comments(for: sam).map(\.text) == ["Steady week"])
    }

    /// The song the reviewer read is gone from the library, though a cover
    /// of its title is there: the goal keeps the reviewer's words.
    @Test func aGoalOnAPartOfASongGoneFromTheLibraryComesInWords() throws {
        // Arrange
        let goal = PracticeReport.SuggestedGoal(
            day: Self.nextMonday,
            target: .cleanStreak(
                song: basketCaseInReport, count: 10, part: .init(id: chorus.id, name: "Chorus")),
            cleanInARow: 5, naming: \.name)

        // Act: taken in where Basket Case is the cover alone
        let goals = try Self.accept(goal, songs: [basketCaseCover])

        // Assert
        #expect(goals.map(\.aim) == [.words("Basket Case, Chorus: 10 clean in a row")])
    }
}
