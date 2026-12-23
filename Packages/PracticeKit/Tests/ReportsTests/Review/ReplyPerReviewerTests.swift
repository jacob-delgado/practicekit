import Foundation
import Reports
import Testing

/// Each reviewer's reply to a report is their own: one reviewing after
/// another on this Mac starts blank, and what they send never carries,
/// nor changes, the other's comments, so nothing is ever sent under
/// someone else's name.
@MainActor
struct ReplyPerReviewerTests {
    private static let monday = OpenedReport.monday

    @Test func aReviewerAfterAnotherStartsBlankAndNeverSendsTheirComments() throws {
        // Arrange: Ms. Lee's comment sent
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let lee = opened.model()
        lee.read()
        lee.draft[day: Self.monday] = "Lovely tone."
        try lee.send(by: "Ms. Lee", to: opened.root.appending(path: "Lee.practicereport"))

        // Act: Mr. Park opens the report, writes and sends
        let park = opened.model(reviewer: "Mr. Park")
        park.read()
        let opening = park.draft
        park.draft[day: Self.monday] += "Mind the bridge."
        try park.send(by: "Mr. Park", to: opened.root.appending(path: "Park.practicereport"))

        // Assert: blank, none of Ms. Lee's comments sent, hers kept as sent
        #expect(opening == ReplyDraft())
        let parks = Set(opened.comments(of: park.draft).map(\.id))
        #expect(parks.isDisjoint(with: opened.comments(of: lee.draft).map(\.id)))
        #expect(
            try opened.drafts.draft(for: opened.report)[day: Self.monday] == "Lovely tone.")
    }

    /// A name longer than a folder's name can be still keeps its own
    /// reply, apart from another's alike but at its end.
    @Test func aReviewerWithALongNameKeepsTheirOwnReply() throws {
        // Arrange: two names of 169 bytes, alike but at the end
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let long = String(repeating: "Ms. Lee of the Conservatory ", count: 6)
        let first = ReplyDrafts(inLibrary: opened.library, reviewer: long + "A")
        let second = ReplyDrafts(inLibrary: opened.library, reviewer: long + "B")
        var draft = ReplyDraft()
        draft[day: Self.monday] = "Lovely tone."

        // Act
        try first.keep(draft, for: opened.report)

        // Assert: kept, and the other's reply still blank
        #expect(try first.draft(for: opened.report)[day: Self.monday] == "Lovely tone.")
        #expect(try second.draft(for: opened.report) == ReplyDraft())
    }

    /// Quit knows a reply by its report and reviewer, so one reviewer's
    /// reply lost isn't taken for another's to the same report.
    @Test func aReplyIsKnownByItsReportAndReviewer() throws {
        // Arrange: Ms. Lee's and Mr. Park's windows on the report, and
        // Ms. Lee's opened again
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let windows = [opened.model(), opened.model(reviewer: "Mr. Park"), opened.model()]

        // Act
        windows.forEach { $0.read() }
        let replies = windows.map { $0.replyID?.uuid }

        // Assert: Ms. Lee's the same each time, Mr. Park's another
        #expect(replies[0] != nil)
        #expect(replies[0] == replies[2])
        #expect(replies[0] != replies[1])
        #expect(replies[1] != nil)
    }
}
