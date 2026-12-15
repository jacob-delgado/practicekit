import Foundation
import Journal
import Reports
import Testing

/// Each report's reply as last sent, kept beside the reviewer's library, so
/// a report opened again goes on from it.
@MainActor
struct ReplyDraftsTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// A folder of its own for the drafts.
    private static func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "ReplyDrafts-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    /// Sam's journal with a session on Monday, and the report on their week.
    @MainActor
    private struct Reported {
        let journal: Journal
        let sam: Person
        let report: PracticeReport

        init() throws {
            journal = try Journal(url: nil)
            sam = try journal.addPerson(named: "Sam", role: .student)
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, songPath: "Green Day/Basket Case",
                steps: [("song", 10)], at: ReplyDraftsTests.monday)
            try journal.finish(session, at: ReplyDraftsTests.monday + 600, pausedSeconds: 0)
            report = try PracticeReport.make(from: journal, for: sam, in: ReplyDraftsTests.week)
        }
    }

    @Test func aReplySentAgainAfterTheReportIsOpenedAgainIsTakenInOnce() throws {
        // Arrange: a comment sent, and the draft kept as the window closed
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let reported = try Reported()
        let (journal, report) = (reported.journal, reported.report)
        let drafts = ReplyDrafts(folder: folder)
        var draft = ReplyDraft()
        draft[day: Self.monday] = "Lovely tone."
        try draft.reply(to: report, by: "Ms. Lee", at: Self.monday + 86_400).takeIn(
            to: journal, songPaths: [])
        try drafts.keep(draft, for: report)

        // Act: the report opened again, a sentence added, and sent again
        var reopened = try drafts.draft(for: report)
        reopened[day: Self.monday] += " Mind the bridge."
        let changed = try reopened.reply(to: report, by: "Ms. Lee", at: Self.monday + 2 * 86_400)
            .takeIn(to: journal, songPaths: [])

        // Assert: one comment, as last sent
        #expect(changed == .init(brought: 1, takenBack: 0))
        #expect(
            try journal.comments(for: reported.sam).map(\.text) == ["Lovely tone. Mind the bridge."]
        )
    }

    /// A reply kept as this version first wrote it, with Monday's
    /// comment: every field, and no version.
    nonisolated static let keptAtFirst = """
        {
          "marked" : {},
          "removedGoals" : [],
          "sessions" : [],
          "suggestedGoals" : [],
          "written" : [
            { "day" : { "_0" : "2026-11-30T12:00:00.000Z" } },
            { "id" : "6A1087AF-A329-42A5-A659-A3876B3A45E2", "text" : "Lovely tone" }
          ]
        }
        """

    /// What a reply kept by one version holds when another reads it: a
    /// field it doesn't know, one it doesn't write yet. Either way its
    /// comments read, or the next send would bring them twice.
    @Test(arguments: [
        keptAtFirst,
        keptAtFirst.replacing(#""removedGoals" : [],"#, with: #""laterField" : 3,"#),
    ])
    func aReplyKeptByAnotherVersionStillReads(_ kept: String) throws {
        // Arrange
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try Reported().report
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try kept.write(
            to: folder.appending(path: "\(report.id.uuidString).json"), atomically: true,
            encoding: .utf8)

        // Act
        let draft = try ReplyDrafts(folder: folder).draft(for: report)

        // Assert
        #expect(draft[day: Self.monday] == "Lovely tone")
    }

    /// A reply kept by a newer version, written to the kept file in
    /// `folder` for `report`.
    private static func keepAsANewerVersion(
        for report: PracticeReport, in folder: URL
    ) throws
        -> URL
    {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "\(report.id.uuidString).json")
        try Self.keptAtFirst.replacing(#""marked" : {},"#, with: #""marked" : {}, "version" : 99,"#)
            .write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// A field a newer version gave another meaning would be misread, so
    /// a reply it kept is refused, and left as it is for that version.
    @Test func aReplyKeptByANewerVersionIsRefusedAndLeftAsItIs() throws {
        // Arrange
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try Reported().report
        let file = try Self.keepAsANewerVersion(for: report, in: folder)
        let kept = try Data(contentsOf: file)

        // Act & Assert
        #expect(throws: ReplyDrafts.Failure.newerVersion) {
            try ReplyDrafts(folder: folder).draft(for: report)
        }
        #expect(try Data(contentsOf: file) == kept)
    }

    @Test func aReplyKeptByANewerVersionIsNeverKeptOver() throws {
        // Arrange
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try Reported().report
        let file = try Self.keepAsANewerVersion(for: report, in: folder)
        let kept = try Data(contentsOf: file)
        var sent = ReplyDraft()
        sent.onAllTheDays = "A steady week"

        // Act & Assert
        #expect(throws: ReplyDrafts.Failure.newerVersion) {
            try ReplyDrafts(folder: folder).keep(sent, for: report)
        }
        #expect(try Data(contentsOf: file) == kept)
    }

    @Test func aKeptReplyNoVersionCanReadIsKeptAsideFromTheNextSend() throws {
        // Arrange: the reply kept can't be understood
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try Reported().report
        let drafts = ReplyDrafts(folder: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "not a reply".write(
            to: folder.appending(path: "\(report.id.uuidString).json"), atomically: true,
            encoding: .utf8)
        #expect(throws: (any Error).self) { try drafts.draft(for: report) }

        // Act: a reply sent, and kept
        var sent = ReplyDraft()
        sent.onAllTheDays = "A steady week"
        try drafts.keep(sent, for: report)

        // Assert: the one that couldn't be read is still there, beside it
        let aside = folder.appending(path: "\(report.id.uuidString).damaged.json")
        #expect(try String(contentsOf: aside, encoding: .utf8) == "not a reply")
        #expect(try drafts.draft(for: report).onAllTheDays == "A steady week")
    }

    @Test func aKeptReplySetAsideIsCarriedAndRestoredAsItIs() throws {
        // Arrange: a reply no version reads, set aside
        let folder = Self.folder()
        let elsewhere = Self.folder()
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: elsewhere)
        }
        let report = try Reported().report
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "not a reply".write(
            to: folder.appending(path: "\(report.id.uuidString).json"), atomically: true,
            encoding: .utf8)
        #expect(throws: (any Error).self) { try ReplyDrafts(folder: folder).draft(for: report) }

        // Act
        let restored = try ReplyDrafts(folder: elsewhere).restore(
            ReplyDrafts(folder: folder).allKept().files)

        // Assert
        let aside = elsewhere.appending(path: "\(report.id.uuidString).damaged.json")
        #expect(restored == 1)
        #expect(try String(contentsOf: aside, encoding: .utf8) == "not a reply")
    }

    @Test func aReportWithNoReplyKeptOpensOnABlankDraft() throws {
        // Arrange: another report's reply kept
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let reported = try Reported()
        let report = reported.report
        let other = try PracticeReport.make(
            from: reported.journal, for: reported.sam, in: Self.week)
        let drafts = ReplyDrafts(folder: folder)
        var written = ReplyDraft()
        written.onAllTheDays = "A steady week"
        try drafts.keep(written, for: other)

        // Act
        let draft = try drafts.draft(for: report)

        // Assert
        #expect(draft == ReplyDraft())
    }

    @Test func theReplyAsWrittenIsKeptApartFromTheOneSent() throws {
        // Arrange: a reply sent, then more written
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try Reported().report
        let drafts = ReplyDrafts(folder: folder)
        var sent = ReplyDraft()
        sent.onAllTheDays = "A steady week."
        var written = sent
        written.onAllTheDays = "A steady week. Mind the bridge."
        let writtenBefore = try drafts.written(for: report)

        // Act
        try drafts.keep(sent, for: report)
        try drafts.keepWritten(written, for: report)

        // Assert
        #expect(writtenBefore == nil)
        #expect(try drafts.draft(for: report) == sent)
        #expect(try drafts.written(for: report) == written)
    }

    @Test func aReplySetAsideByItsDateIsCarriedAndNotGoneOnFrom() throws {
        // Arrange: a reply sent, and more written
        let folder = Self.folder()
        let elsewhere = Self.folder()
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: elsewhere)
        }
        let report = try Reported().report
        let drafts = ReplyDrafts(folder: folder)
        var draft = ReplyDraft()
        draft.onAllTheDays = "A steady week."
        try drafts.keep(draft, for: report)
        try drafts.keepWritten(draft, for: report)

        // Act
        let sentAside = try #require(try drafts.setAside(.sent, of: report))
        let writtenAside = try #require(try drafts.setAside(.written, of: report))
        let restored = try ReplyDrafts(folder: elsewhere).restore(drafts.allKept().files)

        // Assert: neither gone on from, both carried as they are
        let id = report.id.uuidString
        let dated = /[0-9A-F-]+(\.written)?\.[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{6}\.json/
        #expect(sentAside.hasPrefix("\(id).2") && sentAside.wholeMatch(of: dated) != nil)
        #expect(
            writtenAside.hasPrefix("\(id).written.2") && writtenAside.wholeMatch(of: dated) != nil)
        #expect(try drafts.draft(for: report) == ReplyDraft())
        #expect(try drafts.written(for: report) == nil)
        #expect(try drafts.setAside(.sent, of: report) == nil)
        #expect(restored == 2)
    }
}
