import Foundation
import Journal
import Reports
import SwiftData
import Testing

/// A journal version 27 kept, from before sends were noted beside what it
/// took in: an unknown send counts as older than any real one.
@MainActor
struct ReplyVersion27Tests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// A journal from before sends were noted: what it took in has no time
    /// beside it, so any reply counts as sent after it.
    @Test func aVersion27JournalKeepsWhatItTookInAndItsAnswers() throws {
        // Arrange: a store written by version 27, with Sam, a comment
        // taken in and a mark declined
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionTwentySeven-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let comment = PracticeReport.Comment(sessionID: nil, day: Self.monday, text: "Lovely tone")
        let mark = PracticeReport.SongStatus(song: "Basket Case", status: "ableToPlay")
        do {
            let schema = Schema(versionedSchema: JournalSchemaV27.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            let sam = Person(name: "Sam", role: .student, color: "blue")
            container.mainContext.insert(sam)
            let kept = ReportComment(
                id: comment.id, personID: sam.id, author: "Ms. Lee", text: comment.text,
                receivedAt: Self.monday)
            kept.day = comment.day
            container.mainContext.insert(kept)
            let declined = ReportSuggestion(
                id: mark.id, personID: sam.id, author: "Ms. Lee", kind: .status)
            declined.songPath = "Green Day/Basket Case"
            declined.status = mark.status
            declined.answerValue = ReportSuggestion.Answer.declined.rawValue
            container.mainContext.insert(declined)
            try container.mainContext.save()
        }

        // Act: opened, and the reply taken in again
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.comments = [comment]
        reply.marks = [mark]
        let changed = try reply.takeIn(to: journal, songPaths: ["Green Day/Basket Case"])

        // Assert: the comment once, the mark still declined
        #expect(changed == .nothing)
        #expect(try journal.comments(for: sam).map(\.text) == ["Lovely tone"])
        #expect(try journal.pendingSuggestions(for: sam).isEmpty)
    }

    /// A comment a version-27 journal took in has no send noted beside
    /// it, and when it came in says only that its reply was sent by then:
    /// a later reply may have been sent before that. An unknown send
    /// counts as older than any real one, so an edit sent the evening
    /// before the first reply was opened still comes in.
    @Test func aVersion27CommentTakesAnEditSentBeforeItWasTakenIn() throws {
        // Arrange: Monday's reply, taken in on Tuesday by version 27
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionTwentySevenEdit-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        let comment = PracticeReport.Comment(
            sessionID: nil, day: Self.monday, text: "Lovely tone, and even")
        try Self.writeVersion27Store(at: url) { context, sam in
            context.insert(
                ReportComment(
                    id: comment.id, personID: sam.id, author: "Ms. Lee", text: "Lovely tone",
                    receivedAt: Self.monday + 86_400))
        }
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee", at: Self.monday + 43_200)
        reply.comments = [comment]

        // Act: the edit, sent Monday evening, opened after the update
        let changed = try reply.takeIn(to: journal, songPaths: [])

        // Assert
        #expect(changed == .init(brought: 1, takenBack: 0))
        #expect(try journal.comments(for: sam).map(\.text) == ["Lovely tone, and even"])
    }

    /// A mark a version-27 journal took in has no send noted beside it
    /// either, and keeps no time of its own: by the same rule as a
    /// comment, the first reply opened after the update stands, so a
    /// mark it says otherwise waits for an answer again.
    @Test func aVersion27MarkTakesTheFirstReplyOpenedAfterTheUpdate() throws {
        // Arrange: Fully Learned, accepted under version 27
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionTwentySevenMark-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        let mark = PracticeReport.SongStatus(song: "Basket Case", status: "ableToPlay")
        try Self.writeVersion27Store(at: url) { context, sam in
            let accepted = ReportSuggestion(
                id: mark.id, personID: sam.id, author: "Ms. Lee", kind: .status)
            accepted.songPath = "Green Day/Basket Case"
            accepted.status = "fullyLearned"
            accepted.answerValue = ReportSuggestion.Answer.accepted.rawValue
            context.insert(accepted)
        }
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee", at: Self.monday)
        reply.marks = [mark]

        // Act: a reply saying Able to Play, opened after the update
        let changed = try reply.takeIn(to: journal, songPaths: ["Green Day/Basket Case"])

        // Assert
        #expect(changed == .init(brought: 1, takenBack: 0))
        #expect(try journal.pendingSuggestions(for: sam).map(\.status) == ["ableToPlay"])
    }
}

extension ReplyVersion27Tests {
    /// Writes a journal store at `url` as version 27 did, with Sam and what
    /// `keep` adds for them.
    private static func writeVersion27Store(
        at url: URL, keeping keep: (ModelContext, Person) throws -> Void
    ) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: JournalSchemaV27.self)
        let container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let sam = Person(name: "Sam", role: .student, color: "blue")
        container.mainContext.insert(sam)
        try keep(container.mainContext, sam)
        try container.mainContext.save()
    }
}
