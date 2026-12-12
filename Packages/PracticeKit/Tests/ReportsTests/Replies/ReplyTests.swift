import Foundation
import Journal
import Reports
import SwiftData
import Testing

/// A reply to a report taken back into the person's journal: comments,
/// suggestions to accept or decline, and who may take one in.
@MainActor
struct ReplyTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// A journal with Sam's session on Monday, on Basket Case, which they
    /// are working on.
    private static func journal() throws -> (Journal, Person) {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Green Day/Basket Case",
            steps: [("song", 10)], at: monday)
        try journal.finish(session, at: monday + 600, pausedSeconds: 0)
        try journal.setStatus(.workingOn, of: "Green Day/Basket Case", for: sam, at: monday)
        return (journal, sam)
    }

    @Test func aReplyComesBackAsCommentsAndSuggestionsToAccept() throws {
        // Arrange: a teacher replies with a comment, a goal and a mark
        let (journal, sam) = try Self.journal()
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)
        var reply = report.reply(by: "Ms. Lee")
        let session = try #require(report.sessions.first)
        reply.comments = [.init(id: UUID(), sessionID: session.id, day: nil, text: "Nice and even")]
        reply.suggestedGoals = [
            .init(id: UUID(), day: Self.monday + 7 * 86_400, text: "Verse at 90 BPM")
        ]
        reply.marks = [.init(id: UUID(), song: "Basket Case", status: "ableToPlay")]

        // Act: taken in twice
        let added = try reply.takeIn(to: journal, songPaths: ["Green Day/Basket Case"])
        let again = try reply.takeIn(to: journal, songPaths: ["Green Day/Basket Case"])
        let pending = try journal.pendingSuggestions(for: sam)
        for suggestion in pending { try journal.accept(suggestion, for: sam, at: Self.monday) }

        // Assert
        #expect(added == 3 && again == 0)
        #expect(try journal.comments(for: sam).map(\.text) == ["Nice and even"])
        #expect(pending.count == 2)
        #expect(try journal.statuses(for: sam)["Green Day/Basket Case"] == .ableToPlay)
        let goals = try journal.goals(for: sam, on: Self.monday + 7 * 86_400)
        #expect(goals.map(\.text) == ["Verse at 90 BPM"])
        #expect(goals.first?.source == .teacher)
        #expect(try journal.pendingSuggestions(for: sam).isEmpty)
    }

    @Test func aCommentOnADayComesBackOnThatDay() throws {
        // Arrange: a reviewer comments on Monday as a whole
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.comments = [
            .init(sessionID: nil, day: Self.monday, text: "At 0:42 in the take: lovely tone")
        ]

        // Act
        try reply.takeIn(to: journal, songPaths: [])

        // Assert: on the day, about no one session
        let comment = try #require(try journal.comments(for: sam).first)
        #expect(comment.day == Self.monday && comment.sessionID == nil)
        #expect(comment.text == "At 0:42 in the take: lovely tone")
    }

    @Test func aCommentOnAllTheDaysComesBackOnThoseDays() throws {
        // Arrange: a reviewer comments on the report's days as a whole
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.comments = [.init(sessionID: nil, day: nil, text: "A steady week")]

        // Act
        try reply.takeIn(to: journal, songPaths: [])

        // Assert: about the report's days, not one day nor one session
        let comment = try #require(try journal.comments(for: sam).first)
        #expect(comment.day == nil && comment.sessionID == nil)
        #expect(try journal.commentPeriods(for: sam) == [comment.id: Self.week])
    }

    /// Ms. Lee's comment on Nov 27 to Dec 11, `end` its last day's end:
    /// now, as the report was made, or as Dec 12 begins.
    private static func commentOnTwoWeeks(
        ending end: (Date) -> Date
    ) throws -> (Journal, Person) {
        let (journal, sam) = try journal()
        let calendar = Calendar.current
        let first = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 11, day: 27)))
        let dec12 = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 12)))
        try journal.receive(
            ReportComment(
                id: UUID(), personID: sam.id, author: "Ms. Lee", text: "A steady two weeks",
                receivedAt: dec12),
            sentAt: dec12, about: DateInterval(start: first, end: end(dec12)))
        return (journal, sam)
    }

    /// A report runs to the start of the next day, or to when it was
    /// made: here Dec 11 at 3 p.m.
    @Test(arguments: [0, 9])
    func aCommentOnAllTheDaysIsHeadedByItsAuthorAndDays(hoursBeforeDec12: Int) throws {
        // Arrange
        let calendar = Calendar.current
        let (journal, sam) = try Self.commentOnTwoWeeks {
            $0 - Double(hoursBeforeDec12) * 3_600
        }
        let dec1 = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        let december = try #require(calendar.dateInterval(of: .month, for: dec1))

        // Act
        let comments = try journal.periodComments(for: sam, in: december)

        // Assert
        #expect(comments.map { $0.heading(calendar: calendar) } == ["Ms. Lee, Nov 27 – Dec 11"])
        #expect(comments.map(\.comment.text) == ["A steady two weeks"])
    }

    @Test(arguments: [(11, 1), (12, 1), (10, 0), (1, 0)])
    func aCommentOnAllTheDaysIsInEachMonthItTouches(month: Int, count: Int) throws {
        // Arrange: Nov 27 to Dec 11
        let calendar = Calendar.current
        let (journal, sam) = try Self.commentOnTwoWeeks { $0 }
        let start = try #require(
            calendar.date(
                from: DateComponents(year: month == 1 ? 2027 : 2026, month: month, day: 1)))
        let interval = try #require(calendar.dateInterval(of: .month, for: start))

        // Act
        let comments = try journal.periodComments(for: sam, in: interval)

        // Assert
        #expect(comments.count == count)
    }

    @Test func aCommentOnOneDayIsHeadedByThatDayAlone() throws {
        // Arrange: about Dec 1 alone
        let (journal, sam) = try Self.journal()
        let calendar = Calendar.current
        let dec1 = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        try journal.receive(
            ReportComment(
                id: UUID(), personID: sam.id, author: "Ms. Lee", text: "Good", receivedAt: dec1),
            sentAt: dec1, about: DateInterval(start: dec1, duration: 86_400))
        let december = try #require(calendar.dateInterval(of: .month, for: dec1))

        // Act
        let comments = try journal.periodComments(for: sam, in: december)

        // Assert
        #expect(comments.map { $0.heading(calendar: calendar) } == ["Ms. Lee, Dec 1"])
    }

    @Test func aVersion25JournalTakesInACommentOnAllTheDays() throws {
        // Arrange: a store written by version 25, with Sam
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionTwentySix-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV25.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(Person(name: "Sam", role: .student, color: "blue"))
            try container.mainContext.save()
        }

        // Act: opened, and a reply with a comment on all the days taken in
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.comments = [.init(sessionID: nil, day: nil, text: "Keep going")]
        try reply.takeIn(to: journal, songPaths: [])

        // Assert
        #expect(Array(try journal.commentPeriods(for: sam).values) == [Self.week])
    }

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
        #expect(changed == 0)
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
        #expect(changed == 1)
        #expect(try journal.comments(for: sam).map(\.text) == ["Lovely tone, and even"])
    }

    /// An older PracticeKit took in a comment on all the days and a goal
    /// with a number without what it now keeps beside them; taking the
    /// reply in again adds those.
    @Test func aReplyTakenInByAnOlderVersionGetsWhatItLeftOut() throws {
        // Arrange: the comment and the suggestion, as an older version kept them
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        let comment = PracticeReport.Comment(sessionID: nil, day: nil, text: "A steady week")
        let goal = PracticeReport.SuggestedGoal(
            day: Self.monday + 7 * 86_400, target: .tempo(song: "Basket Case", bpm: 90),
            cleanInARow: 5)
        reply.comments = [comment]
        reply.suggestedGoals = [goal]
        try journal.receive(
            ReportComment(
                id: comment.id, personID: sam.id, author: "Ms. Lee", text: comment.text,
                receivedAt: Self.monday),
            sentAt: Self.monday)
        let suggestion = ReportSuggestion(
            id: goal.id, personID: sam.id, author: "Ms. Lee", kind: .goal)
        suggestion.text = goal.text
        suggestion.day = goal.day
        try journal.receive(suggestion, sentAt: Self.monday)

        // Act
        let added = try reply.takeIn(to: journal, songPaths: ["Green Day/Basket Case"])

        // Assert: the comment on its days, the goal tracked by its number
        #expect(added == 2)
        #expect(try journal.comments(for: sam).count == 1)
        #expect(try journal.commentPeriods(for: sam) == [comment.id: Self.week])
        let pending = try #require(try journal.pendingSuggestions(for: sam).first)
        try journal.accept(pending, for: sam, at: Self.monday)
        let goals = try journal.goals(for: sam, on: goal.day)
        #expect(goals.map(\.kind) == [.tempo])
        #expect(try journal.targets(of: goals).values.first == 90)
    }

    @Test func aDeclinedSuggestionChangesNothing() throws {
        // Arrange
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.marks = [.init(id: UUID(), song: "Basket Case", status: "fullyLearned")]
        try reply.takeIn(to: journal, songPaths: ["Green Day/Basket Case"])

        // Act
        for suggestion in try journal.pendingSuggestions(for: sam) {
            try journal.decline(suggestion)
        }

        // Assert
        #expect(try journal.statuses(for: sam)["Green Day/Basket Case"] == .workingOn)
        #expect(try journal.pendingSuggestions(for: sam).isEmpty)
    }

    @Test func aReportIsNotAReplyAndStrangersAreRefused() throws {
        // Arrange
        let (journal, sam) = try Self.journal()
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)
        let other = try Journal(url: nil)

        // Act & Assert
        #expect(throws: PracticeReport.ReplyFailure.notAReply) {
            try report.takeIn(to: journal, songPaths: [])
        }
        #expect(throws: PracticeReport.ReplyFailure.unknownPerson) {
            try report.reply(by: "Ms. Lee").takeIn(to: other, songPaths: [])
        }
    }
}

extension ReplyTests {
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
