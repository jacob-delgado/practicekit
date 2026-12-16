import Foundation
import Journal
import Testing

/// A reviewer's replies taken in, carried by a backup: the comments and
/// suggestions with when the reply each last came in was sent.
@MainActor
struct ArchivedRepliesTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let tuesday = monday + 86_400
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// Sam's journal with a reply sent on Tuesday taken in: a comment on
    /// the week as a whole, a goal of 90 BPM on the verse, accepted, and
    /// a mark still waiting for an answer.
    private static func journalWithReplies() throws -> (Journal, Person) {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let comment = ReportComment(
            id: UUID(), personID: sam.id, author: "Ms. Lee", text: "Lovely tone",
            receivedAt: tuesday)
        try journal.receive(comment, sentAt: tuesday, about: week)
        let goal = ReportSuggestion(id: UUID(), personID: sam.id, author: "Ms. Lee", kind: .goal)
        goal.text = "Verse at 90 BPM"
        goal.day = monday + 7 * 86_400
        try journal.receive(
            goal, sentAt: tuesday,
            target: SuggestedGoalTarget(
                suggestionID: goal.id, personID: sam.id, kind: .tempo, value: 90, item: "Verse"))
        try journal.accept(goal, for: sam, at: tuesday)
        let mark = ReportSuggestion(id: UUID(), personID: sam.id, author: "Ms. Lee", kind: .status)
        mark.songPath = "Green Day/Basket Case"
        mark.status = SongProgress.Status.ableToPlay.rawValue
        try journal.receive(mark, sentAt: tuesday)
        return (journal, sam)
    }

    @Test func aBackupRestoredIntoAnEmptyJournalHoldsTheRepliesTakenIn() throws {
        // Arrange
        let (journal, _) = try Self.journalWithReplies()
        let original = try journal.archive()

        // Act: through JSON, into a new journal
        let decoded = try JSONDecoder().decode(
            JournalArchive.self, from: try JSONEncoder().encode(original))
        let restored = try Journal(url: nil)
        try restored.restore(decoded)

        // Assert: the comment with its days, the goal accepted with its
        // number, and the mark waiting, each with when it was sent
        let sam = try #require(try restored.people().first)
        #expect(try restored.comments(for: sam).map(\.text) == ["Lovely tone"])
        let always = DateInterval(start: .distantPast, end: .distantFuture)
        #expect(try restored.periodComments(for: sam, in: always).map(\.days) == [Self.week])
        #expect(try restored.pendingSuggestions(for: sam).map(\.kind) == [.status])
        let again = try restored.archive()
        #expect(again.reportComments == original.reportComments)
        #expect(
            again.reportSuggestions.count == 2
                && original.reportSuggestions.allSatisfy(again.reportSuggestions.contains))
    }

    @Test func aReplySentBeforeTheOneTakenInChangesNothingOnceRestored() throws {
        // Arrange: the backup restored into a new journal
        let (journal, sam) = try Self.journalWithReplies()
        let restored = try Journal(url: nil)
        try restored.restore(try journal.archive())
        let comment = try #require(try journal.comments(for: sam).first)

        // Act: the comment as an earlier reply, sent on Monday, had it
        let changed = try restored.receive(
            ReportComment(
                id: comment.id, personID: sam.id, author: "Ms. Lee", text: "Nice tone",
                receivedAt: Self.monday),
            sentAt: Self.monday)

        // Assert: Tuesday's words stand
        #expect(!changed)
        #expect(try restored.comments(for: sam).map(\.text) == ["Lovely tone"])
    }
}
