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

    /// A field a newer version gave another meaning would be misread, so
    /// a reply it kept is refused, and the window says it couldn't be read.
    @Test func aReplyKeptByANewerVersionIsRefused() throws {
        // Arrange
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = try Reported().report
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Self.keptAtFirst.replacing(#""marked" : {},"#, with: #""marked" : {}, "version" : 99,"#)
            .write(
                to: folder.appending(path: "\(report.id.uuidString).json"), atomically: true,
                encoding: .utf8)

        // Act & Assert
        #expect(throws: DecodingError.self) { try ReplyDrafts(folder: folder).draft(for: report) }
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
}
