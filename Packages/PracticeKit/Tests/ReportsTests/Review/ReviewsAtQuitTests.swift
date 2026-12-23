import Foundation
import Reports
import Testing

/// The replies Quit asks about: a closed window's reply that couldn't be
/// kept is held to try again, but never over a window opened on its
/// report since, whose reply goes on from what was kept and is the newer.
@MainActor
struct ReviewsAtQuitTests {
    private static let monday = OpenedReport.monday

    /// A window on `opened`'s report with a comment written that couldn't
    /// be kept: the replies' folder is blocked until the caller frees it.
    private static func notKept(_ opened: OpenedReport) throws -> ReviewModel {
        let model = opened.model()
        model.read()
        try "in the way".write(to: opened.drafts.folder, atomically: true, encoding: .utf8)
        model.draft[day: monday] = "Lovely tone."
        model.keepWhatWaits()
        return model
    }

    /// The reply kept for `opened`'s report set aside, dated, each read.
    private static func setAside(in opened: OpenedReport) throws -> [Data] {
        let id = opened.report.id.uuidString
        return try FileManager.default.contentsOfDirectory(
            atPath: opened.drafts.folder.path(percentEncoded: false)
        ).filter { $0.hasPrefix("\(id).2") }.map {
            try Data(contentsOf: opened.drafts.folder.appending(path: $0))
        }
    }

    @Test func aClosedReplyNotKeptIsLetGoOnceItsReportOpensAgain() throws {
        // Arrange: closed with Close Anyway, then the folder freed
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var reviews = ReviewsAtQuit()
        let closed = try Self.notKept(opened)
        reviews.join(closed)
        reviews.closed(closed)
        let heldOnClosing = reviews.all.contains { $0 === closed }
        try FileManager.default.removeItem(at: opened.drafts.folder)

        // Act: the report opens again, in a new window
        let reopened = opened.model()
        reopened.read()
        reviews.join(reopened)

        // Assert: Quit tries only the newer window's
        #expect(heldOnClosing)
        #expect(reviews.all.map(ObjectIdentifier.init) == [ObjectIdentifier(reopened)])
    }

    @Test func aReplyNotKeptClosedWhileAnotherWindowShowsItsReportIsNotHeld() throws {
        // Arrange: two windows on the report, the first's reply not kept
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var reviews = ReviewsAtQuit()
        let other = opened.model()
        other.read()
        reviews.join(other)
        let closing = try Self.notKept(opened)
        reviews.join(closing)

        // Act
        reviews.closed(closing)

        // Assert
        #expect(reviews.all.map(ObjectIdentifier.init) == [ObjectIdentifier(other)])
    }

    @Test func aClosedReplyNotKeptIsHeldWhileNoWindowShowsItsReport() throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var reviews = ReviewsAtQuit()
        let closing = try Self.notKept(opened)
        reviews.join(closing)

        // Act
        reviews.closed(closing)

        // Assert: still asked about, and tried again, at Quit
        #expect(reviews.all.map(ObjectIdentifier.init) == [ObjectIdentifier(closing)])
        #expect(reviews.showing.isEmpty)
    }

    @Test func aReplyNotKeptGoesOnWhenItsReviewerIsChosenAgain() throws {
        // Arrange: Ms. Lee's comment not kept, then Mr. Park chosen
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var reviews = ReviewsAtQuit()
        let replies = opened.replies()
        let lee = replies.reply(by: OpenedReport.reviewer)
        lee.read()
        reviews.join(lee)
        try "in the way".write(to: opened.drafts.folder, atomically: true, encoding: .utf8)
        lee.draft[day: Self.monday] = "Lovely tone."
        lee.keepWhatWaits()
        reviews.closed(lee)
        let park = replies.reply(by: "Mr. Park")
        park.read()
        reviews.join(park)
        reviews.closed(park)

        // Act: Ms. Lee chosen again
        let again = replies.reply(by: OpenedReport.reviewer)
        again.read()
        reviews.join(again)

        // Assert: her comment goes on, and Quit asks about it
        #expect(again.draft[day: Self.monday] == "Lovely tone.")
        #expect(
            reviews.all.contains {
                $0.lostAtQuit != nil && $0.draft[day: Self.monday] == "Lovely tone."
            })
    }

    @Test func quitNeverKeepsAClosedReplyOverACopyNowANewerVersions() throws {
        // Arrange: a reply sent over one unreadable while its folder took
        // no changes, its window closed, then that copy a newer version's
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.drafts.keep(ReplyDraft(), for: opened.report)
        try opened.lockTheKeptReply()
        var reviews = ReviewsAtQuit()
        let closed = opened.model()
        closed.read()
        reviews.join(closed)
        closed.draft[day: Self.monday] = "Lovely tone."
        try opened.lockTheRepliesFolder()
        defer { try? opened.lockTheRepliesFolder(writable: true) }
        try closed.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        reviews.closed(closed)
        try opened.lockTheRepliesFolder(writable: true)
        try opened.lockTheKeptReply(readable: true)
        try opened.keepTheReplyAsANewerVersion()
        let newer = try Data(contentsOf: opened.keptFile)

        // Act: Quit tries again each reply it holds
        for review in reviews.all { review.retry() }

        // Assert: said, and left where that version goes on from it
        #expect(reviews.all.map(ObjectIdentifier.init) == [ObjectIdentifier(closed)])
        #expect(closed.sentProblem == .newerVersion)
        #expect(try Data(contentsOf: opened.keptFile) == newer)
    }

    /// A drive unplugged after a reply sent couldn't be kept hides the
    /// copy before: Quit's Try Again while it's gone never takes it for
    /// none, so once the drive is back, holding a copy this Mac never read,
    /// that copy is set aside, dated, before the reply is kept.
    @Test func quitTryingAgainWhileTheDriveIsUnpluggedNeverKeepsOverACopyItNeverRead() throws {
        // Arrange: a reply sent while its folder took no changes, its
        // window closed, then the drive unplugged
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.drafts.keep(ReplyDraft(), for: opened.report)
        var reviews = ReviewsAtQuit()
        let closed = opened.model()
        closed.read()
        reviews.join(closed)
        closed.draft.onAllTheDays = "A steady week."
        try opened.lockTheRepliesFolder()
        try closed.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        try opened.lockTheRepliesFolder(writable: true)
        reviews.closed(closed)
        try opened.unplugTheDrive()

        // Act: Quit tries again while the drive is gone
        for review in reviews.all { review.retry() }

        // Assert: still not kept
        #expect(closed.sentProblem == .notKept(closed.draft))

        // Act: Quit tries again once the drive is back, holding a reply
        // sent from another Mac while it was away
        try opened.plugInTheDrive()
        var elsewhere = ReplyDraft()
        elsewhere.onAllTheDays = "Sent from the studio."
        try opened.drafts.keep(elsewhere, for: opened.report)
        let neverRead = try Data(contentsOf: opened.keptFile)
        for review in reviews.all { review.retry() }

        // Assert: kept as sent, the one never read beside it, dated
        #expect(closed.sentProblem == nil)
        #expect(try opened.drafts.draft(for: opened.report).onAllTheDays == "A steady week.")
        #expect(try Self.setAside(in: opened) == [neverRead])
    }

    /// A copy this Mac couldn't read is set aside before a reply is kept
    /// over it, even after it was gone as a keep failed: should it be
    /// back by Quit's Try Again, it is set aside, dated, still unread.
    @Test func quitTryingAgainSetsAsideACopyNeverReadThatWasGoneAsAKeepFailed() throws {
        // Arrange: the reply sent before unreadable as the window opened,
        // then moved away, and a reply sent while its folder took no
        // changes
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var before = ReplyDraft()
        before.onAllTheDays = "Lovely tone."
        try opened.drafts.keep(before, for: opened.report)
        let neverRead = try Data(contentsOf: opened.keptFile)
        try opened.lockTheKeptReply()
        var reviews = ReviewsAtQuit()
        let closed = opened.model()
        closed.read()
        reviews.join(closed)
        let away = opened.root.appending(path: "Away.json")
        try opened.lockTheKeptReply(readable: true)
        try FileManager.default.moveItem(at: opened.keptFile, to: away)
        closed.draft.onAllTheDays = "A steady week."
        try opened.lockTheRepliesFolder()
        try closed.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        try opened.lockTheRepliesFolder(writable: true)
        reviews.closed(closed)

        // Act: Quit tries again with that copy back
        try FileManager.default.moveItem(at: away, to: opened.keptFile)
        for review in reviews.all { review.retry() }

        // Assert: kept as sent, the one never read beside it, dated
        #expect(closed.sentProblem == nil)
        #expect(try opened.drafts.draft(for: opened.report).onAllTheDays == "A steady week.")
        #expect(try Self.setAside(in: opened) == [neverRead])
    }

    /// A window closed on a reply sent and kept isn't held for Quit, though
    /// the reply as written couldn't be kept over a newer version's copy:
    /// what was written is the reply sent, so Quit has nothing to ask.
    @Test func aReplySentOverANewerVersionsWrittenCopyIsntHeldAtQuit() throws {
        // Arrange: a reply sent over a newer version's copy as written
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion(.written)
        var reviews = ReviewsAtQuit()
        let model = opened.model()
        model.read()
        reviews.join(model)
        model.draft[day: Self.monday] = "Lovely tone."
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Act
        reviews.closed(model)

        // Assert
        #expect(reviews.all.isEmpty)
    }

    @Test func aWindowShowingAReportIsFoundByItsReport() throws {
        // Arrange: a window on the report, read
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var reviews = ReviewsAtQuit()
        let model = opened.model()
        model.read()

        // Act
        reviews.join(model)

        // Assert: found by its report, with the file it opened; no other
        #expect(reviews.review(showing: opened.report.id) === model)
        #expect(reviews.review(showing: opened.report.id)?.url == opened.root)
        #expect(reviews.review(showing: UUID()) == nil)
    }
}
