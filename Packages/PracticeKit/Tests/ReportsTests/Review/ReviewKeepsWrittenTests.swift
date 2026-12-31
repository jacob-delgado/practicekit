import Foundation
import Journal
import Reports
import Testing

/// The reply as written, kept as a Mac app keeps a draft: the window
/// closing or the app quitting loses nothing written, and only what
/// couldn't be kept is asked about.
@MainActor
struct ReviewKeepsWrittenTests {
    private static let monday = OpenedReport.monday

    @Test func aReplyWrittenIsKeptAsTheWindowCloses() throws {
        // Arrange: a comment written, not sent
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let closing = opened.model()
        closing.read()
        closing.draft[day: Self.monday] = "Lovely tone."

        // Act: the window closes, and the report opens again
        closing.keepWhatWaits()
        let reopened = opened.model()
        reopened.read()

        // Assert: nothing to lose, and the reply goes on from what was written
        #expect(closing.writtenKeeping == .kept)
        #expect(closing.lostOnClosing == nil)
        #expect(closing.lostAtQuit == nil)
        #expect(reopened.draft[day: Self.monday] == "Lovely tone.")
    }

    /// A change waits its half second, then is kept: the wait here
    /// ends at once, so the test never waits for the clock.
    @Test(.timeLimit(.minutes(1)))
    func aChangeIsKeptOnceItsWaitEnds() async throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model(waitingToKeep: {})
        model.read()

        // Act: a comment written, then a wait until it is kept
        model.draft[day: Self.monday] = "Lovely tone."
        let waiting = model.writtenKeeping
        for await isKept in Observations({ model.writtenKeeping == .kept }) where isKept { break }

        // Assert
        #expect(waiting == .waiting)
        #expect(try opened.drafts.written(for: opened.report)?[day: Self.monday] == "Lovely tone.")
    }

    @Test func whatIsWrittenSinceASendIsKeptUnderTheIdentitiesSent() throws {
        // Arrange: a comment sent, then changed, and a goal removed
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model()
        model.read()
        model.draft.onAllTheDays = "A steady week."
        model.draft[day: Self.monday] = "Lovely tone."
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))
        let sentIDs = opened.comments(of: model.draft).map(\.id)
        model.draft.onAllTheDays = ""
        model.draft[day: Self.monday] = "Lovely tone. Mind the bridge."

        // Act
        model.keepWhatWaits()
        let reopened = opened.model()
        reopened.read()

        // Assert: the comment cleared stays cleared, the other changed,
        // under the identity it was sent with
        let comments = opened.comments(of: reopened.draft)
        #expect(comments.map(\.text) == ["Lovely tone. Mind the bridge."])
        #expect(comments.map(\.id) == [sentIDs[1]])
        #expect(reopened.draft.onAllTheDays.isEmpty)
    }

    @Test func aCommentClearedAndAGoalRemovedSinceASendStayGoneGoingOnFromIt() {
        // Arrange: a reply sent with a comment and a goal, then the comment
        // cleared and the goal removed
        var sent = ReplyDraft()
        sent.onAllTheDays = "A steady week."
        sent.suggestedGoals = [
            PracticeReport.SuggestedGoal(day: Self.monday + 7 * 86_400, text: "Verse by heart")
        ]
        var written = sent
        written.onAllTheDays = ""
        written.suggestedGoals = []

        // Act
        let going = written.goingOn(from: sent)

        // Assert
        #expect(going.onAllTheDays.isEmpty)
        #expect(going.suggestedGoals.isEmpty)
    }

    @Test func aReplyWrittenThatCantBeKeptIsAskedAboutAndTriedAgain() throws {
        // Arrange: the replies' folder can't be made
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model()
        model.read()
        try "in the way".write(to: opened.drafts.folder, atomically: true, encoding: .utf8)
        model.draft[day: Self.monday] = "Lovely tone."
        model.keepWhatWaits()
        let lost = model.lostOnClosing

        // Act: the folder free again, then Try Again
        try FileManager.default.removeItem(at: opened.drafts.folder)
        model.retry()

        // Assert: said, and kept once tried again
        #expect(
            lost
                == "This Mac couldn't keep your reply to Sam's report as you wrote it. If you "
                + "close this window now, what you wrote since it was last kept is lost.")
        #expect(model.writtenKeeping == .kept)
        #expect(model.lostOnClosing == nil)
        #expect(try opened.drafts.written(for: opened.report)?[day: Self.monday] == "Lovely tone.")
    }

    @Test func aReplySentButNotKeptThenChangedAsksAboutBoth() throws {
        // Arrange: a reply sent while the replies' folder can't be made
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        let model = opened.model()
        model.read()
        try "in the way".write(to: opened.drafts.folder, atomically: true, encoding: .utf8)
        model.draft[day: Self.monday] = "Lovely tone."
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Act: changed since, and not kept either
        model.draft[day: Self.monday] = "Lovely tone. Mind the bridge."
        model.keepWhatWaits()

        // Assert
        #expect(
            model.lostOnClosing
                == "Your reply to Sam's report was sent, but this Mac couldn't keep its copy to go "
                + "on from. If you close this window now, comments you send Sam next may show up "
                + "twice for Sam. This Mac couldn't keep your reply to Sam's report as you wrote "
                + "it. If you close this window now, what you wrote since it was last kept is "
                + "lost.")
    }

    @Test func aSendKeepsTheReplyKeptBeforeThatCouldntBeReadBesideIt() throws {
        // Arrange: a reply sent before that couldn't be read as the window
        // opened
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var before = ReplyDraft()
        before[day: Self.monday] = "Lovely tone."
        try opened.drafts.keep(before, for: opened.report)
        try opened.lockTheKeptReply()
        let model = opened.model()
        model.read()
        model.draft.onAllTheDays = "A steady week."

        // Act
        try model.send(by: "Ms. Lee", to: opened.root.appending(path: "Reply.practicereport"))

        // Assert: both kept, the one before under its name and date
        let names = try FileManager.default.contentsOfDirectory(
            atPath: opened.drafts.folder.path(percentEncoded: false))
        let id = opened.report.id.uuidString
        let aside = try #require(names.first { $0.hasPrefix("\(id).2") })
        #expect(aside.wholeMatch(of: /.+\.[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{6}\.json/) != nil)
        let asideFile = opened.drafts.folder.appending(path: aside)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o644], ofItemAtPath: asideFile.path(percentEncoded: false))
        let kept = try FileCoding.decoder.decode(
            ReplyDraft.self, from: Data(contentsOf: asideFile))
        #expect(kept[day: Self.monday] == "Lovely tone.")
        #expect(try opened.drafts.draft(for: opened.report).onAllTheDays == "A steady week.")
    }

    /// Closing while a change waits its half second over a newer
    /// version's copy asks first, as the keep it waits for can't keep it:
    /// the first change, and one after a keep that failed.
    @Test(arguments: [false, true])
    func aChangeWaitingOverANewerVersionsCopyIsAskedAboutOnClosing(
        afterAFailedKeep: Bool
    ) throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion(.written)
        let model = opened.model()
        model.read()
        if afterAFailedKeep {
            model.draft.onAllTheDays = "A steady week."
            model.keepWhatWaits()
        }

        // Act: a comment written here, its keep still waiting
        model.draft[day: Self.monday] = "Lovely tone."

        // Assert
        #expect(model.writtenKeeping == .waiting)
        #expect(
            model.lostOnClosing
                == "This Mac couldn't keep your reply to Sam's report as you wrote it. If you "
                + "close this window now, what you wrote since it was last kept is lost.")
    }
}
