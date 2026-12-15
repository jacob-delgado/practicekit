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

    @Test func quitTryingAgainWhileTheDriveIsUnpluggedSetsTheOneBeforeAsideOnceItIsBack()
        throws
    {
        // Arrange: a reply sent over one unreadable while its folder took
        // no changes, its window closed, then the drive unplugged
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var before = ReplyDraft()
        before.onAllTheDays = "Lovely tone."
        try opened.drafts.keep(before, for: opened.report)
        let kept = try Data(contentsOf: opened.keptFile)
        try opened.lockTheKeptReply()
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

        // Act: Quit tries again once it's back
        try opened.plugInTheDrive()
        for review in reviews.all { review.retry() }

        // Assert: kept as sent, the one before beside it, dated
        let id = opened.report.id.uuidString
        let aside = try FileManager.default.contentsOfDirectory(
            atPath: opened.drafts.folder.path(percentEncoded: false)
        ).filter { $0.hasPrefix("\(id).2") }.map { opened.drafts.folder.appending(path: $0) }
        for file in aside {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o644], ofItemAtPath: file.path(percentEncoded: false))
        }
        #expect(closed.sentProblem == nil)
        #expect(try opened.drafts.draft(for: opened.report).onAllTheDays == "A steady week.")
        #expect(try aside.map { try Data(contentsOf: $0) } == [kept])
    }
}
