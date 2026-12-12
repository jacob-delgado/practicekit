import Foundation
import Journal
import Reports
import Testing

/// The review window: a report read once as it opens, the reply sent
/// before gone on from, and each reply sent kept, without ever losing
/// what the reviewer is writing.
@MainActor
struct ReviewModelTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// A report on Sam's week with one session, and a folder of its own
    /// for the replies kept, under `root`.
    @MainActor
    private struct Opened {
        let root: URL
        let report: PracticeReport
        let drafts: ReplyDrafts

        init() throws {
            root = FileManager.default.temporaryDirectory.appending(
                path: "ReviewModel-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let journal = try Journal(url: nil)
            let sam = try journal.addPerson(named: "Sam", role: .student)
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, songPath: "Green Day/Basket Case",
                steps: [("song", 10)], at: ReviewModelTests.monday)
            try journal.finish(session, at: ReviewModelTests.monday + 600, pausedSeconds: 0)
            report = try PracticeReport.make(from: journal, for: sam, in: ReviewModelTests.week)
            drafts = ReplyDrafts(
                folder: root.appending(path: "replies", directoryHint: .isDirectory))
        }

        /// The window on the report, its replies kept in `drafts`.
        func model() -> ReviewModel {
            ReviewModel(url: root, readReport: { [report] _ in report }, drafts: drafts)
        }

        /// Where the reply to the report is kept.
        var keptFile: URL { drafts.folder.appending(path: "\(report.id.uuidString).json") }

        /// Leaves a kept reply no version can read.
        func damageTheKeptReply() throws {
            try FileManager.default.createDirectory(
                at: drafts.folder, withIntermediateDirectories: true)
            try "not a reply".write(to: keptFile, atomically: true, encoding: .utf8)
        }

        /// The comments a send of `draft` would carry.
        func comments(of draft: ReplyDraft) throws -> [PracticeReport.Comment] {
            try draft.reply(to: report, by: "Ms. Lee", at: ReviewModelTests.monday).comments
        }
    }

    @Test func aReportOpenedAgainGoesOnFromTheReplySent() throws {
        // Arrange: a comment sent
        let opened = try Opened()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let sending = opened.model()
        sending.read()
        sending.draft[day: Self.monday] = "Lovely tone."
        try sending.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Act: the report opened again
        let reopened = opened.model()
        reopened.read()

        // Assert: the comment, under the identity it was sent with
        #expect(reopened.draftProblem == nil)
        #expect(try opened.comments(of: reopened.draft) == opened.comments(of: sending.draft))
    }

    @Test func readingAgainKeepsTheReplyBeingWritten() throws {
        // Arrange: the window read, and a comment written
        let opened = try Opened()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model()
        model.read()
        model.draft[day: Self.monday] = "Lovely tone."

        // Act: the window's task runs again, as it does when it shows again
        model.read()

        // Assert
        #expect(model.draft[day: Self.monday] == "Lovely tone.")
    }

    @Test func tryingAgainGoesOnFromTheKeptReplyAndKeepsWhatWasWritten() throws {
        // Arrange: the reply sent before unreadable as the window opened
        let opened = try Opened()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var sent = ReplyDraft()
        sent.onAllTheDays = "A steady week."
        sent[day: Self.monday] = "Lovely tone."
        let sentIDs = try opened.comments(of: sent).map(\.id)
        try opened.damageTheKeptReply()
        let model = opened.model()
        model.read()
        let problem = model.draftProblem

        // Act: Monday's comment written again, the reply read again
        model.draft[day: Self.monday] = "Lovely tone. Mind the bridge."
        try opened.drafts.keep(sent, for: opened.report)
        model.retry()

        // Assert: what was written stays, under the identities sent before
        #expect(problem == .notRead)
        #expect(model.draftProblem == nil)
        let comments = try opened.comments(of: model.draft)
        #expect(comments.map(\.text) == ["A steady week.", "Lovely tone. Mind the bridge."])
        #expect(comments.map(\.id) == sentIDs)
    }

    @Test func tryingAgainKeepsTheReplyAsSentNotAsWrittenSince() throws {
        // Arrange: a reply sent, but not kept, as its folder can't be made
        let opened = try Opened()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model()
        model.read()
        model.draft[day: Self.monday] = "Lovely tone."
        let sent = model.draft
        try "in the way".write(to: opened.drafts.folder, atomically: true, encoding: .utf8)
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        let problem = model.draftProblem

        // Act: more written, the folder free again, then Try Again
        model.draft[day: Self.monday] = "Lovely tone. Not sent yet."
        try FileManager.default.removeItem(at: opened.drafts.folder)
        model.retry()

        // Assert: the reply kept is the one sent
        #expect(problem == .notKept(sent))
        #expect(model.draftProblem == nil)
        #expect(try opened.drafts.draft(for: opened.report)[day: Self.monday] == "Lovely tone.")
        #expect(model.draft[day: Self.monday] == "Lovely tone. Not sent yet.")
    }
}
