import Foundation
import Reports
import Testing

/// What Try Again does with each of this Mac's copies of the reply: the
/// one sent and the one written, read again or kept, each as its trouble
/// allows, never over a copy that couldn't be read.
@MainActor
struct ReviewTryAgainTests {
    private static let monday = OpenedReport.monday

    /// `opened`'s report with "Lovely tone." sent to it, and kept as sent.
    private static func sentBefore(_ opened: OpenedReport) throws {
        var sent = ReplyDraft()
        sent[day: monday] = "Lovely tone."
        try opened.drafts.keep(sent, for: opened.report)
    }

    /// The names of the files kept in `opened`'s replies folder.
    private static func keptNames(_ opened: OpenedReport) throws -> [String] {
        try FileManager.default.contentsOfDirectory(
            atPath: opened.drafts.folder.path(percentEncoded: false))
    }

    @Test func theReplySentReadOnceItCanBeIsKeptAsWritten() throws {
        // Arrange: the reply sent before unreadable as the window opened
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.sentBefore(opened)
        try opened.lockTheKeptReply()
        let model = opened.model()
        model.read()
        try opened.lockTheKeptReply(readable: true)

        // Act
        model.retry()

        // Assert: gone on from, and kept as written under the identity sent
        let written = try #require(try opened.drafts.written(for: opened.report))
        #expect(written[day: Self.monday] == "Lovely tone.")
        #expect(opened.comments(of: written) == opened.comments(of: model.draft))
        #expect(model.writtenKeeping == .kept)
    }

    @Test func theReplySentReadLeavesTheOneWrittenThatCantBeReadWhereItIs() throws {
        // Arrange: neither copy readable as the window opened
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.sentBefore(opened)
        try opened.drafts.keepWritten(ReplyDraft(), for: opened.report)
        try opened.lockTheKeptReply()
        try opened.lockTheKeptReply(.written)
        let model = opened.model()
        model.read()
        try opened.lockTheKeptReply(readable: true)

        // Act: Try Again once the reply sent can be read
        model.retry()

        // Assert: the one written left for Try Again to read, not set aside
        let id = opened.report.id.uuidString
        #expect(model.sentProblem == nil)
        #expect(model.writtenProblem == .notRead)
        #expect(try Self.keptNames(opened).sorted() == ["\(id).json", "\(id).written.json"])
    }

    @Test func theReplySentReadIsNotKeptOverOneWrittenByANewerVersion() throws {
        // Arrange: the reply sent unreadable, the one written a newer
        // version's
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.sentBefore(opened)
        try opened.keepTheReplyAsANewerVersion(.written)
        try opened.lockTheKeptReply()
        let model = opened.model()
        model.read()
        try opened.lockTheKeptReply(readable: true)

        // Act
        model.retry()

        // Assert: nothing tried, so nothing more to lose than before
        #expect(model.sentProblem == nil)
        #expect(model.writtenKeeping == .kept)
        #expect(model.lostOnClosing == nil)
    }

    @Test func aReplySentTriedAgainAndFoundANewerVersionsIsNeverKeptOver() throws {
        // Arrange: the reply sent before a newer version's, unreadable as
        // the window opened, then read by Try Again
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion()
        let newer = try Data(contentsOf: opened.keptFile)
        try opened.lockTheKeptReply()
        let model = opened.model()
        model.read()
        try opened.lockTheKeptReply(readable: true)
        model.retry()
        model.draft[day: Self.monday] = "Lovely tone."

        // Act
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Assert: said, and left as it is, where that version goes on from it
        #expect(model.sentProblem == .newerVersion)
        #expect(try Data(contentsOf: opened.keptFile) == newer)
    }

    @Test func aReplySentOverOneThatCantBeReadSetsThatAsideBeforeKeepingIt() throws {
        // Arrange: the reply sent before unreadable, then a send while its
        // folder takes no changes, so neither is set aside nor kept
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.sentBefore(opened)
        try opened.lockTheKeptReply()
        let model = opened.model()
        model.read()
        model.draft.onAllTheDays = "A steady week."
        try opened.lockTheRepliesFolder()
        defer { try? opened.lockTheRepliesFolder(writable: true) }
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        let notKept = model.sentProblem
        try opened.lockTheRepliesFolder(writable: true)

        // Act
        model.retry()

        // Assert: the one before kept beside it, under its date
        let id = opened.report.id.uuidString
        #expect(notKept == .notKept(model.draft))
        #expect(model.sentProblem == nil)
        #expect(try Self.keptNames(opened).contains { $0.hasPrefix("\(id).2") })
        #expect(try opened.drafts.draft(for: opened.report).onAllTheDays == "A steady week.")
    }

    @Test func aReplySentOverOneUnreadableThatIsNowANewerVersionsIsNeverKeptOverIt() throws {
        // Arrange: the reply sent before unreadable, a send while its
        // folder takes no changes, then that copy a newer version's
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.sentBefore(opened)
        try opened.lockTheKeptReply()
        let model = opened.model()
        model.read()
        model.draft.onAllTheDays = "A steady week."
        try opened.lockTheRepliesFolder()
        defer { try? opened.lockTheRepliesFolder(writable: true) }
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        try opened.lockTheRepliesFolder(writable: true)
        try opened.lockTheKeptReply(readable: true)
        try opened.keepTheReplyAsANewerVersion()
        let newer = try Data(contentsOf: opened.keptFile)

        // Act
        model.retry()

        // Assert: said, and left where that version goes on from it
        let id = opened.report.id.uuidString
        #expect(model.sentProblem == .newerVersion)
        #expect(try Data(contentsOf: opened.keptFile) == newer)
        #expect(try !Self.keptNames(opened).contains { $0.hasPrefix("\(id).2") })
    }

    /// A drive unplugged as the window opens hides the reply sent before:
    /// it's said as unread, never taken for none, and set aside, dated,
    /// once the drive is back, before a reply sent meanwhile is kept.
    @Test func aReplySentWhileItsDriveIsUnpluggedSetsTheOneBeforeAsideOnceItIsBack() throws {
        // Arrange: a reply sent before, then the drive unplugged
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.sentBefore(opened)
        let before = try Data(contentsOf: opened.keptFile)
        try opened.unplugTheDrive()
        let model = opened.model()

        // Act: open
        model.read()

        // Assert: said, with Try Again
        #expect(model.sentProblem == .notRead)

        // Act: a reply sent while the drive is gone, then Try Again once
        // it's back
        model.draft.onAllTheDays = "A steady week."
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        try opened.plugInTheDrive()
        model.retry()

        // Assert: kept as sent, the one before beside it, dated
        let id = opened.report.id.uuidString
        let aside = try Self.keptNames(opened).filter { $0.hasPrefix("\(id).2") }
        #expect(model.sentProblem == nil)
        #expect(try opened.drafts.draft(for: opened.report).onAllTheDays == "A steady week.")
        #expect(
            try aside.map { try Data(contentsOf: opened.drafts.folder.appending(path: $0)) }
                == [before])
    }

    /// A copy read as the window opened that can't be read by the time a
    /// reply sent is kept is never kept over: Try Again sets it aside,
    /// dated, unread, then keeps the reply as sent.
    @Test func aReplySentOverOneThatTurnedUnreadableIsKeptByTryAgain() throws {
        // Arrange: the reply sent before read as the window opened, then
        // unreadable as a reply is sent
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.sentBefore(opened)
        let model = opened.model()
        model.read()
        try opened.lockTheKeptReply()
        model.draft.onAllTheDays = "A steady week."
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        let notKept = model.sentProblem

        // Act
        model.retry()

        // Assert: kept as sent, the one before beside it, dated
        let id = opened.report.id.uuidString
        #expect(notKept == .notKept(model.draft))
        #expect(model.sentProblem == nil)
        #expect(try opened.drafts.draft(for: opened.report).onAllTheDays == "A steady week.")
        #expect(try Self.keptNames(opened).contains { $0.hasPrefix("\(id).2") })
    }

    /// A copy read as a newer version's that can't be read by the time a
    /// reply sent is kept over it is still a newer version's: never set
    /// aside nor kept over, by Try Again either.
    @Test func aNewerVersionsCopyThatTurnedUnreadableIsNeverSetAsideByTryAgain() throws {
        // Arrange: a newer version's copy read as the window opened, then
        // unreadable, its folder still taking changes, as a reply is sent
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion()
        let newer = try Data(contentsOf: opened.keptFile)
        let model = opened.model()
        model.read()
        try opened.lockTheKeptReply()
        model.draft.onAllTheDays = "A steady week."
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Act
        model.retry()

        // Assert: said, and left where that version goes on from it
        try opened.lockTheKeptReply(readable: true)
        let id = opened.report.id.uuidString
        #expect(model.sentProblem == .newerVersion)
        #expect(try Data(contentsOf: opened.keptFile) == newer)
        #expect(try !Self.keptNames(opened).contains { $0.hasPrefix("\(id).2") })
    }

    /// A copy read as a newer version's that's gone by the time a reply
    /// sent can't be kept is no newer version's to say: the reply waits
    /// for Try Again, which keeps it.
    @Test func aReplySentOnceANewerVersionsCopyIsGoneIsKeptByTryAgain() throws {
        // Arrange: a newer version's copy read as the window opened, then
        // gone, and a reply sent while its folder takes no changes
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion()
        let model = opened.model()
        model.read()
        try FileManager.default.removeItem(at: opened.keptFile)
        model.draft.onAllTheDays = "A steady week."
        try opened.lockTheRepliesFolder()
        defer { try? opened.lockTheRepliesFolder(writable: true) }
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        let notKept = model.sentProblem
        try opened.lockTheRepliesFolder(writable: true)

        // Act
        model.retry()

        // Assert
        #expect(notKept == .notKept(model.draft))
        #expect(model.sentProblem == nil)
        #expect(try opened.drafts.draft(for: opened.report).onAllTheDays == "A steady week.")
    }
}
