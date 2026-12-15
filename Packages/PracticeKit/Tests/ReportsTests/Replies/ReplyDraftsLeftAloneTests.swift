import Foundation
import Reports
import Testing

/// The copies of a reply `ReplyDrafts` leaves as they are: one it can't
/// read, or see, may be anything, a newer version's among them, so it is
/// never kept over, nor taken for none; one a newer version kept is
/// never set aside, out of the way of the version that goes on from it.
@MainActor
struct ReplyDraftsLeftAloneTests {
    /// Keeps `draft` in `opened`'s drafts as `copy` of the reply.
    private static func keep(
        _ draft: ReplyDraft, as copy: ReplyDrafts.Copy, in opened: OpenedReport
    ) throws {
        switch copy {
        case .sent: try opened.drafts.keep(draft, for: opened.report)
        case .written: try opened.drafts.keepWritten(draft, for: opened.report)
        }
    }

    /// `copy` of the reply kept in `opened`'s drafts, read.
    private static func read(
        _ copy: ReplyDrafts.Copy, in opened: OpenedReport
    ) throws
        -> ReplyDraft?
    {
        switch copy {
        case .sent: try opened.drafts.draft(for: opened.report)
        case .written: try opened.drafts.written(for: opened.report)
        }
    }

    /// Lets no one search `opened`'s replies folder, so what's in it
    /// can't be seen, or, `searchable`, lets it be again.
    private static func hideTheRepliesFolder(
        of opened: OpenedReport, searchable: Bool = false
    ) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: searchable ? 0o755 : 0o644],
            ofItemAtPath: opened.drafts.folder.path(percentEncoded: false))
    }

    @Test(arguments: [ReplyDrafts.Copy.sent, .written])
    func aReplyIsNeverKeptOverACopyThatCantBeRead(_ copy: ReplyDrafts.Copy) throws {
        // Arrange: a copy kept, then locked, so it can't be read
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        var before = ReplyDraft()
        before.onAllTheDays = "Lovely tone."
        try Self.keep(before, as: copy, in: opened)
        let kept = try Data(contentsOf: opened.file(of: copy))
        try opened.lockTheKeptReply(copy)
        var next = ReplyDraft()
        next.onAllTheDays = "A steady week."

        // Act & Assert
        #expect(throws: ReplyDrafts.Failure.unreadable) {
            try Self.keep(next, as: copy, in: opened)
        }
        try opened.lockTheKeptReply(copy, readable: true)
        #expect(try Data(contentsOf: opened.file(of: copy)) == kept)
    }

    /// A folder that can't be searched hides whether a copy is in it, so
    /// none is taken to be there: setting one aside fails, to try again.
    @Test(arguments: [ReplyDrafts.Copy.sent, .written])
    func aCopyInAFolderThatCantBeSearchedIsNeverTakenForNone(_ copy: ReplyDrafts.Copy) throws {
        // Arrange: a copy kept, then its folder unsearchable
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.keep(ReplyDraft(), as: copy, in: opened)
        try Self.hideTheRepliesFolder(of: opened)
        defer { try? Self.hideTheRepliesFolder(of: opened, searchable: true) }

        // Act & Assert
        #expect(throws: ReplyDrafts.Failure.unreadable) {
            try opened.drafts.setAside(copy, of: opened.report)
        }
        try Self.hideTheRepliesFolder(of: opened, searchable: true)
        #expect(
            FileManager.default.fileExists(
                atPath: opened.file(of: copy).path(percentEncoded: false)))
    }

    /// A library that can't be seen, as on a drive unplugged, may hold
    /// any reply, so none missing from it is taken for none: it is read
    /// as one that can't be, never set aside as none, nor kept over.
    @Test(arguments: [ReplyDrafts.Copy.sent, .written])
    func aCopyOnADriveUnpluggedIsNeverTakenForNone(_ copy: ReplyDrafts.Copy) throws {
        // Arrange: a copy kept, then its drive unplugged
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try Self.keep(ReplyDraft(), as: copy, in: opened)
        try opened.unplugTheDrive()

        // Act & Assert
        #expect(throws: ReplyDrafts.Failure.unreadable) { try Self.read(copy, in: opened) }
        #expect(throws: ReplyDrafts.Failure.unreadable) {
            try opened.drafts.setAside(copy, of: opened.report)
        }
        #expect(throws: ReplyDrafts.Failure.unreadable) {
            try Self.keep(ReplyDraft(), as: copy, in: opened)
        }
    }

    /// A backup made with the library's drive unplugged carries no reply,
    /// and says so, never that none was ever sent.
    @Test func aBackupWithTheDriveUnpluggedNamesTheRepliesLeftOut() throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.drafts.keep(ReplyDraft(), for: opened.report)
        try opened.unplugTheDrive()

        // Act
        let carried = opened.drafts.allKept()

        // Assert
        #expect(carried.files.isEmpty)
        #expect(carried.unread == [opened.drafts.folder.lastPathComponent])
    }

    @Test(arguments: [ReplyDrafts.Copy.sent, .written])
    func aCopyANewerVersionKeptIsNeverSetAside(_ copy: ReplyDrafts.Copy) throws {
        // Arrange
        let opened = try OpenedReport()
        defer { try? FileManager.default.removeItem(at: opened.root) }
        try opened.keepTheReplyAsANewerVersion(copy)
        let kept = try Data(contentsOf: opened.file(of: copy))

        // Act & Assert
        #expect(throws: ReplyDrafts.Failure.newerVersion) {
            try opened.drafts.setAside(copy, of: opened.report)
        }
        #expect(try Data(contentsOf: opened.file(of: copy)) == kept)
    }
}
