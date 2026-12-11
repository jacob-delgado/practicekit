import Foundation
import Journal
import Reports
import Testing

/// A reply as the reviewer writes it, sent once or more.
@MainActor
struct ReplyDraftTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)
    private static let basketCase = "Green Day/Basket Case"

    /// A journal with Sam's session on Monday, on Basket Case, which they
    /// are working on, and the report on their week.
    @MainActor
    private struct Reported {
        let journal: Journal
        let sam: Person
        let report: PracticeReport

        init() throws {
            let monday = ReplyDraftTests.monday
            let song = ReplyDraftTests.basketCase
            journal = try Journal(url: nil)
            sam = try journal.addPerson(named: "Sam", role: .student)
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, songPath: song, steps: [("song", 10)], at: monday)
            try journal.finish(session, at: monday + 600, pausedSeconds: 0)
            try journal.setStatus(.workingOn, of: song, for: sam, at: monday)
            report = try PracticeReport.make(from: journal, for: sam, in: ReplyDraftTests.week)
        }
    }

    /// The reply to `report` that sending `draft` saves.
    private static func sent(_ draft: ReplyDraft, to report: PracticeReport) -> PracticeReport {
        var reply = report.reply(by: "Ms. Lee")
        reply.comments = draft.comments
        reply.marks = draft.marks(changing: report.songs)
        return reply
    }

    @Test func aReplySentTwiceIsTakenInOnce() throws {
        // Arrange: a comment on the session and on Monday, and a mark,
        // sent, then sent again
        let reported = try Reported()
        let session = try #require(reported.report.sessions.first)
        var draft = ReplyDraft()
        draft[session: session.id] = "Nice and even"
        draft[day: Self.monday] = "Lovely tone"
        draft.mark("Basket Case", as: "ableToPlay")
        let journal = reported.journal
        try Self.sent(draft, to: reported.report).takeIn(
            to: journal, songPaths: [Self.basketCase])

        // Act
        let added = try Self.sent(draft, to: reported.report).takeIn(
            to: journal, songPaths: [Self.basketCase])

        // Assert: each comment and the mark once
        #expect(added == 0)
        #expect(try journal.comments(for: reported.sam).count == 2)
        #expect(try journal.pendingSuggestions(for: reported.sam).count == 1)
    }

    @Test func aCommentWrittenOnKeepsItsIdentity() {
        // Arrange
        var draft = ReplyDraft()
        draft.onAllTheDays = "A steady week"
        let before = draft.comments

        // Act
        draft.onAllTheDays = "A steady week. Well done."

        // Assert
        #expect(draft.comments.map(\.id) == before.map(\.id))
        #expect(draft.comments.map(\.text) == ["A steady week. Well done."])
    }

    @Test func blankCommentsAndMarksThatChangeNothingAreLeftOut() throws {
        // Arrange: a comment cleared, and Basket Case marked as it was
        let report = try Reported().report
        var draft = ReplyDraft()
        draft[day: Self.monday] = "Lovely"
        draft[day: Self.monday] = "  "
        draft.mark("Basket Case", as: "workingOn")

        // Act
        let reply = Self.sent(draft, to: report)

        // Assert
        #expect(reply.comments.isEmpty)
        #expect(reply.marks.isEmpty)
    }
}
