import Foundation
import Reports
import Testing

/// The reply as written before that this Mac can't go on from is never
/// lost without a word, as the reply sent isn't: one that can't be read
/// is left as it is, said with Try Again, and set aside, dated, only once
/// a reply is written over it; one damaged is said where it was set
/// aside; one a newer version kept is left as it is and never kept over.
@MainActor
struct ReviewWrittenProblemTests {
    private static let monday = OpenedReport.monday

    /// `opened`'s report with "Lovely tone." written to it before.
    private static func writtenBefore(_ opened: OpenedReport) throws {
        var written = ReplyDraft()
        written[day: monday] = "Lovely tone."
        try opened.drafts.keepWritten(written, for: opened.report)
    }

    @Test func aReplyWrittenThatCantBeReadIsLeftSaidAndGoneOnFromOnceRead() throws {
        // Arrange: written before, then locked, so it can't be read
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.writtenBefore(opened)
        try opened.lockTheKeptReply(.written)
        let model = opened.model()

        // Act: open
        model.read()

        // Assert: said, with Try Again, and left where it is
        let written = opened.file(of: .written)
        #expect(model.writtenProblem == .notRead)
        #expect(model.writtenProblem?.canTryAgain == true)
        #expect(FileManager.default.fileExists(atPath: written.path(percentEncoded: false)))
        #expect(
            model.writtenProblem?.sentence(writtenTo: "Sam")
                == "This Mac couldn't read its copy of the reply you may have been writing to Sam. "
                + "If there is one, it's kept beside what you write here.")

        // Act: readable again, then Try Again
        try opened.lockTheKeptReply(.written, readable: true)
        model.retry()

        // Assert: gone on from
        #expect(model.writtenProblem == nil)
        #expect(model.draft[day: Self.monday] == "Lovely tone.")
    }

    @Test func writingOverAReplyThatCantBeReadSetsItAsideDatedFirst() throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.writtenBefore(opened)
        try opened.lockTheKeptReply(.written)
        let model = opened.model()
        let folder = opened.drafts.folder.path(percentEncoded: false)
        let id = opened.report.id.uuidString
        let dated = /.+\.written\.[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{6}\.json/

        // Act: open
        model.read()

        // Assert: left where it is, none set aside yet
        let opening = try FileManager.default.contentsOfDirectory(atPath: folder)
        #expect(opening.contains("\(id).written.json"))
        #expect(!opening.contains { $0.wholeMatch(of: dated) != nil })

        // Act: a new comment written, and kept
        model.draft.onAllTheDays = "A steady week."
        model.keepWhatWaits()

        // Assert: the one before kept beside it, under its date
        let names = try FileManager.default.contentsOfDirectory(atPath: folder)
        #expect(names.contains { $0.wholeMatch(of: dated) != nil })
        #expect(try opened.drafts.written(for: opened.report)?.onAllTheDays == "A steady week.")
        #expect(names.contains("\(id).written.json"))
        #expect(model.writtenProblem == nil)
        #expect(model.writtenKeeping == .kept)
    }

    /// What was typed while the reply written before couldn't be read,
    /// nor set aside, is never replaced by it once it can be: Try Again
    /// sets it aside and keeps what was typed.
    @Test func tryAgainKeepsWhatWasTypedOverAReplyThatCouldntBeRead() throws {
        // Arrange: written before, unreadable, and the folder gone too,
        // so a comment typed couldn't set it aside, nor be kept
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.writtenBefore(opened)
        try opened.lockTheKeptReply(.written)
        let model = opened.model()
        model.read()
        try opened.lockTheRepliesFolder()
        defer { try? opened.lockTheRepliesFolder(writable: true) }
        model.draft.onAllTheDays = "A steady week."
        model.keepWhatWaits()
        let notKept = model.writtenKeeping
        try opened.lockTheRepliesFolder(writable: true)
        try opened.lockTheKeptReply(.written, readable: true)

        // Act
        model.retry()

        // Assert: what was typed shown and kept, the one before aside
        #expect(notKept == .notKept)
        #expect(model.draft.onAllTheDays == "A steady week.")
        #expect(try opened.drafts.written(for: opened.report)?.onAllTheDays == "A steady week.")
        #expect(model.writtenKeeping == .kept)
        #expect(model.writtenProblem == nil)
    }

    /// What's typed over a reply written before that couldn't be read is
    /// never replaced by it once it can be, though its keep still waits.
    /// A pin, through the window, of two guards that each hold it alone:
    /// the model reads only while the copy `awaitsRead`, and goes on only
    /// from a read the copy took. It fails only with both gone; the
    /// copy's side of each is tested state by state in `WrittenHereTests`.
    @Test func tryAgainNeverReplacesWhatIsTypedWhileItWaitsToBeKept() throws {
        // Arrange: written before, unreadable, a comment typed over it,
        // its keep waiting, and the one before readable again
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.writtenBefore(opened)
        try opened.lockTheKeptReply(.written)
        let model = opened.model()
        model.read()
        model.draft.onAllTheDays = "A steady week."
        try opened.lockTheKeptReply(.written, readable: true)

        // Act
        model.retry()

        // Assert: what was typed shown, still waiting to be kept
        #expect(model.draft.onAllTheDays == "A steady week.")
        #expect(model.draft[day: Self.monday].isEmpty)
        #expect(model.writtenKeeping == .waiting)
    }

    @Test func aDamagedReplyWrittenIsSaidWhereItWasSetAside() throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.damageTheKeptReply(.written)
        let model = opened.model()

        // Act
        model.read()

        // Assert
        let aside = opened.drafts.folder.appending(
            path: "\(opened.report.id.uuidString).written.damaged.json")
        #expect(model.writtenProblem == .damaged(keptAs: aside))
        #expect(model.writtenProblem?.canTryAgain == false)
        #expect(
            model.writtenProblem?.sentence(writtenTo: "Sam")
                == "This Mac's copy of the reply you were writing to Sam is damaged, so it isn't "
                + "shown. The damaged copy is kept, set aside.")
    }

    @Test func aDamagedReplyWrittenIsStillSaidOnceWhatIsWrittenHereIsKept() throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.damageTheKeptReply(.written)
        let model = opened.model()
        model.read()

        // Act
        model.draft.onAllTheDays = "A steady week."
        model.keepWhatWaits()

        // Assert: said until the window closes, what is written here kept
        let aside = opened.drafts.folder.appending(
            path: "\(opened.report.id.uuidString).written.damaged.json")
        #expect(model.writtenProblem == .damaged(keptAs: aside))
        #expect(model.writtenKeeping == .kept)
        #expect(try opened.drafts.written(for: opened.report)?.onAllTheDays == "A steady week.")
    }

    @Test func aReplyWrittenByANewerVersionIsLeftAsItIsAndNeverKeptOver() throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion(.written)
        let newer = try Data(contentsOf: opened.file(of: .written))
        let model = opened.model()
        model.read()

        // Act: a comment written here
        model.draft.onAllTheDays = "A steady week."
        model.keepWhatWaits()

        // Assert: left as it is, and closing asks before losing what's written
        #expect(try Data(contentsOf: opened.file(of: .written)) == newer)
        #expect(model.writtenProblem == .newerVersion)
        #expect(model.writtenKeeping == .notKept)
        #expect(model.lostOnClosing != nil)
        #expect(
            model.writtenProblem?.sentence(writtenTo: "Sam")
                == "This Mac's copy of the reply you were writing to Sam was kept by a newer "
                + "PracticeKit, so it isn't shown, and what you write here can't be kept. Update "
                + "PracticeKit to go on from it.")
    }

    @Test func whatIsTypedIsNeverKeptOverOneUnreadableThatIsNowANewerVersions() throws {
        // Arrange: written before, unreadable, a comment typed while the
        // folder takes no changes, then the one before a newer version's
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.writtenBefore(opened)
        try opened.lockTheKeptReply(.written)
        let model = opened.model()
        model.read()
        try opened.lockTheRepliesFolder()
        defer { try? opened.lockTheRepliesFolder(writable: true) }
        model.draft.onAllTheDays = "A steady week."
        model.keepWhatWaits()
        try opened.lockTheRepliesFolder(writable: true)
        try opened.lockTheKeptReply(.written, readable: true)
        try opened.keepTheReplyAsANewerVersion(.written)
        let newer = try Data(contentsOf: opened.file(of: .written))

        // Act
        model.retry()

        // Assert: said, left as it is, and closing asks before losing
        // what was typed
        #expect(model.writtenProblem == .newerVersion)
        #expect(model.writtenKeeping == .notKept)
        #expect(try Data(contentsOf: opened.file(of: .written)) == newer)
        #expect(model.lostOnClosing != nil)
    }

    /// A drive unplugged as the window opens hides the reply written
    /// before: it's said as unread, never taken for none, and set aside,
    /// dated, once the drive is back, before what was typed is kept.
    @Test func aReplyWrittenOnADriveUnpluggedAsTheWindowOpensIsSetAsideOnceItIsBack() throws {
        // Arrange: written before, then the drive unplugged
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.writtenBefore(opened)
        let before = try Data(contentsOf: opened.file(of: .written))
        try opened.unplugTheDrive()
        let model = opened.model()

        // Act: open
        model.read()

        // Assert: said, with Try Again
        #expect(model.writtenProblem == .notRead)

        // Act: a comment typed and kept while the drive is gone, then Try
        // Again once it's back
        model.draft.onAllTheDays = "A steady week."
        model.keepWhatWaits()
        try opened.plugInTheDrive()
        model.retry()

        // Assert: what was typed kept, the one before beside it, dated
        let dated = /.+\.written\.[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{6}\.json/
        let aside = try FileManager.default.contentsOfDirectory(
            at: opened.drafts.folder, includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent.wholeMatch(of: dated) != nil }
        #expect(try opened.drafts.written(for: opened.report)?.onAllTheDays == "A steady week.")
        #expect(try aside.map { try Data(contentsOf: $0) } == [before])
        #expect(model.writtenKeeping == .kept)
    }

    /// A copy read as the window opened that can't be read by the time
    /// what's typed is kept is never kept over: once it reads again, Try
    /// Again sets it aside, dated, and keeps what was typed.
    @Test func whatIsTypedOverOneThatTurnedUnreadableIsKeptByTryAgain() throws {
        // Arrange: written before, gone on from as the window opened, then
        // unreadable as a comment typed is kept, then readable again
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.writtenBefore(opened)
        let model = opened.model()
        model.read()
        try opened.lockTheKeptReply(.written)
        model.draft.onAllTheDays = "A steady week."
        model.keepWhatWaits()
        let notKept = model.writtenKeeping
        try opened.lockTheKeptReply(.written, readable: true)
        let before = try Data(contentsOf: opened.file(of: .written))

        // Act
        model.retry()

        // Assert: what was typed shown and kept, the one before beside it
        let dated = /.+\.written\.[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{6}\.json/
        let aside = try FileManager.default.contentsOfDirectory(
            at: opened.drafts.folder, includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent.wholeMatch(of: dated) != nil }
        #expect(notKept == .notKept)
        #expect(model.draft.onAllTheDays == "A steady week.")
        #expect(try opened.drafts.written(for: opened.report)?.onAllTheDays == "A steady week.")
        #expect(try aside.map { try Data(contentsOf: $0) } == [before])
        #expect(model.writtenKeeping == .kept)
    }

    /// A copy read as a newer version's that can't be read by the time
    /// what's typed is kept is still a newer version's: never set aside
    /// nor kept over, by the next change or Try Again either.
    @Test func whatIsTypedOverANewerVersionsCopyThatTurnedUnreadableNeverSetsItAside() throws {
        // Arrange: a newer version's copy read as the window opened, then
        // unreadable, its folder still taking changes, as a comment typed
        // is kept
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion(.written)
        let newer = try Data(contentsOf: opened.file(of: .written))
        let model = opened.model()
        model.read()
        try opened.lockTheKeptReply(.written)
        model.draft.onAllTheDays = "A steady week."
        model.keepWhatWaits()

        // Act: typed on, then Try Again
        model.draft.onAllTheDays = "A steady week, mostly."
        model.keepWhatWaits()
        model.retry()

        // Assert: said, and left where that version goes on from it
        try opened.lockTheKeptReply(.written, readable: true)
        let names = try FileManager.default.contentsOfDirectory(
            atPath: opened.drafts.folder.path(percentEncoded: false))
        #expect(model.writtenProblem == .newerVersion)
        #expect(try Data(contentsOf: opened.file(of: .written)) == newer)
        #expect(!names.contains { $0.contains(".written.2") })
    }

    /// A copy read as a newer version's that a keep finds gone is no
    /// newer version's to say, so the window's own copy, kept in its
    /// place, is set aside, dated, once it can't be read.
    @Test func aNewerVersionsCopyFoundGoneIsNoLongerSaidAndTheOneKeptInItsPlaceIsSetAside()
        throws
    {
        // Arrange: a newer version's copy read as the window opened
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion(.written)
        let model = opened.model()
        model.read()

        // Act: that copy gone, then a comment typed and kept
        try FileManager.default.removeItem(at: opened.file(of: .written))
        model.draft.onAllTheDays = "A steady week."
        model.keepWhatWaits()

        // Assert: kept, and nothing said
        #expect(model.writtenProblem == nil)
        #expect(model.writtenKeeping == .kept)

        // Act: the copy kept here unreadable as more is typed and kept
        try opened.lockTheKeptReply(.written)
        model.draft.onAllTheDays = "A steady week, mostly."
        model.keepWhatWaits()

        // Assert: said as unread
        #expect(model.writtenProblem == .notRead)

        // Act: typed on, and kept
        model.draft.onAllTheDays = "A steady week, mostly in tune."
        model.keepWhatWaits()

        // Assert: kept, the unreadable one beside it, dated
        let names = try FileManager.default.contentsOfDirectory(
            atPath: opened.drafts.folder.path(percentEncoded: false))
        #expect(names.contains { $0.contains(".written.2") })
        #expect(model.writtenKeeping == .kept)
    }
}
