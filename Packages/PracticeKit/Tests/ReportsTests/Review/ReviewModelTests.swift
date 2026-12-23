import Foundation
import Journal
import Reports
import Testing

/// The review window: a report read once as it opens, the reply sent
/// before gone on from, and each reply sent kept, without ever losing
/// what the reviewer is writing.
@MainActor
struct ReviewModelTests {
    private static let monday = OpenedReport.monday

    @Test func aReportOpenedAgainGoesOnFromTheReplySent() throws {
        // Arrange: a comment sent
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let sending = opened.model()
        sending.read()
        sending.draft[day: Self.monday] = "Lovely tone."
        try sending.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Act: the report opened again
        let reopened = opened.model()
        reopened.read()

        // Assert: the comment, under the identity it was sent with
        #expect(reopened.sentProblem == nil)
        #expect(opened.comments(of: reopened.draft) == opened.comments(of: sending.draft))
    }

    @Test func readingAgainKeepsTheReplyBeingWritten() throws {
        // Arrange: the window read, and a comment written
        let opened = try OpenedReport()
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
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var sent = ReplyDraft()
        sent.onAllTheDays = "A steady week."
        sent[day: Self.monday] = "Lovely tone."
        let sentIDs = opened.comments(of: sent).map(\.id)
        try opened.drafts.keep(sent, for: opened.report)
        try opened.lockTheKeptReply()
        let model = opened.model()
        model.read()
        let problem = model.sentProblem

        // Act: Monday's comment written again, the reply read again once
        // it can be
        model.draft[day: Self.monday] = "Lovely tone. Mind the bridge."
        try opened.lockTheKeptReply(readable: true)
        model.retry()

        // Assert: what was written stays, under the identities sent before
        #expect(problem == .notRead)
        #expect(model.sentProblem == nil)
        let comments = opened.comments(of: model.draft)
        #expect(comments.map(\.text) == ["A steady week.", "Lovely tone. Mind the bridge."])
        #expect(comments.map(\.id) == sentIDs)
    }

    @Test func aKeptReplyNoVersionCanReadIsSaidUntilTheWindowCloses() throws {
        // Arrange: the reply sent before can't be understood
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.damageTheKeptReply()
        let model = opened.model()
        model.read()

        // Act
        model.retry()

        // Assert: what is sent again may still arrive twice, and trying
        // again can't change that
        #expect(model.sentProblem != nil)
        #expect(model.sentProblem?.canTryAgain == false)
    }

    @Test func aKeptReplySetAsideIsNamedWhereItIs() throws {
        // Arrange: the reply sent before can't be understood
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.damageTheKeptReply()
        let model = opened.model()

        // Act
        model.read()

        // Assert: where it was set aside, there for Show in Finder
        let aside = opened.drafts.folder.appending(
            path: "\(opened.report.id.uuidString).damaged.json")
        #expect(model.sentProblem == .damaged(keptAs: aside))
        #expect(FileManager.default.fileExists(atPath: aside.path(percentEncoded: false)))
    }

    @Test func aReplySentOverADamagedOneIsKeptAndTheDamageNoLongerSaid() throws {
        // Arrange: the reply sent before damaged, set aside as it was read
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.damageTheKeptReply()
        let model = opened.model()
        model.read()
        model.draft[day: Self.monday] = "Lovely tone."

        // Act
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Assert: kept in its place, to go on from
        #expect(model.sentProblem == nil)
        #expect(try opened.drafts.draft(for: opened.report)[day: Self.monday] == "Lovely tone.")
    }

    @Test func aReplyKeptByANewerVersionIsSaidAndStillThereAfterASend() throws {
        // Arrange: the reply sent before kept by a newer PracticeKit
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion()
        let kept = try Data(contentsOf: opened.keptFile)
        let model = opened.model()
        model.read()
        model.draft[day: Self.monday] = "Lovely tone."

        // Act
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Assert: said, with no Try Again, and the newer version's reply kept as it was
        #expect(model.sentProblem == .newerVersion)
        #expect(model.sentProblem?.canTryAgain == false)
        #expect(try Data(contentsOf: opened.keptFile) == kept)
    }

    @Test func aReplySentOverOneUnreadableAtOpeningAndNowANewerVersionsNeverKeepsOverIt() throws {
        // Arrange: the reply sent before unreadable as the window opened,
        // then a newer version's
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.drafts.keep(ReplyDraft(), for: opened.report)
        try opened.lockTheKeptReply()
        let model = opened.model()
        model.read()
        try opened.lockTheKeptReply(readable: true)
        try opened.keepTheReplyAsANewerVersion()
        let newer = try Data(contentsOf: opened.keptFile)
        model.draft[day: Self.monday] = "Lovely tone."

        // Act
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Assert
        #expect(model.sentProblem == .newerVersion)
        #expect(try Data(contentsOf: opened.keptFile) == newer)
    }

    @Test func tryingAgainKeepsTheReplyAsSentNotAsWrittenSince() throws {
        // Arrange: a reply sent, but not kept, as its folder can't be made
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model()
        model.read()
        model.draft[day: Self.monday] = "Lovely tone."
        let sent = model.draft
        try "in the way".write(to: opened.drafts.folder, atomically: true, encoding: .utf8)
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        let problem = model.sentProblem

        // Act: more written, the folder free again, then Try Again
        model.draft[day: Self.monday] = "Lovely tone. Not sent yet."
        try FileManager.default.removeItem(at: opened.drafts.folder)
        model.retry()

        // Assert: the reply kept is the one sent
        #expect(problem == .notKept(sent))
        #expect(model.sentProblem == nil)
        #expect(try opened.drafts.draft(for: opened.report)[day: Self.monday] == "Lovely tone.")
        #expect(model.draft[day: Self.monday] == "Lovely tone. Not sent yet.")
    }

    @Test func aReplyOpenedLosesNothingAtQuit() throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model()

        // Act
        model.read()

        // Assert
        #expect(model.lostAtQuit == nil)
    }

    @Test func aReplySentLosesNothingAtQuit() throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model()
        model.read()
        model.draft[day: Self.monday] = "Lovely tone."

        // Act
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Assert
        #expect(model.lostAtQuit == nil)
    }

    /// A reply sent and kept loses nothing on closing or at Quit, though
    /// the reply as written couldn't be kept over a newer version's copy:
    /// what was written is the reply sent.
    @Test func aReplySentOverANewerVersionsWrittenCopyLosesNothing() throws {
        // Arrange: a comment written over a newer version's copy
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion(.written)
        let model = opened.model()
        model.read()
        model.draft[day: Self.monday] = "Lovely tone."

        // Act
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Assert: the copy as written not kept, and nothing said to be lost
        #expect(model.writtenKeeping == .notKept)
        #expect(model.lostOnClosing == nil)
        #expect(model.lostAtQuit == nil)
    }

    @Test func aReplySentButNotKeptIsLostAtQuit() throws {
        // Arrange: the replies' folder can't be made
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model()
        model.read()
        model.draft[day: Self.monday] = "Lovely tone."
        try "in the way".write(to: opened.drafts.folder, atomically: true, encoding: .utf8)

        // Act
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Assert
        #expect(
            model.lostAtQuit
                == "Your reply to Sam's report was sent, but this Mac couldn't keep its copy to go "
                + "on from. If you quit now, comments you send Sam next may show up twice for "
                + "Sam.")
    }

    @Test(arguments: [
        PracticeReport.OtherVersion.older(personName: "Sam"), .newer(.report),
    ])
    func aReportAnotherVersionWroteSaysSoInTheWindow(
        refusal: PracticeReport.OtherVersion
    ) throws {
        // Arrange
        let model = ReviewModel(
            url: URL(filePath: "/Reports/Sam.practicekit"), readReport: { _ in throw refusal },
            drafts: nil)

        // Act
        model.read()

        // Assert
        guard case .unreadable(let why) = model.state else {
            Issue.record("The report was read")
            return
        }
        #expect(why == .otherVersion(refusal))
    }
}
