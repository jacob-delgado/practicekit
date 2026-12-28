import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Reports
import Testing

/// Basket Case, the song Sam practiced.
private let basketCase = SongID()
/// Basket Case as the report names it.
private let basketCaseInReport = PracticeReport.Song(id: basketCase, name: "Basket Case")
/// The library holding Basket Case.
private let library: Set<SongID> = [basketCase]

/// A reply to a report taken back into the person's journal: comments,
/// suggestions to accept or decline, and who may take one in.
@MainActor
struct ReplyTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// A journal with Sam's session on Monday, on Basket Case, which they
    /// are working on.
    private static func journal() throws -> (Journal, Person) {
        let journal = try Journal.inMemory(knowing: [basketCase: "Basket Case"])
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: basketCase,
            steps: [(.song, 10)], at: monday)
        try journal.finish(session, at: monday + 600, pausedSeconds: 0)
        try journal.setStatus(.workingOn, of: basketCase, for: sam, at: monday)
        return (journal, sam)
    }

    /// The days each of `person`'s comments on a report's days as a whole
    /// is about, by the comment's identity.
    private static func commentDays(
        in journal: Journal, for person: Person
    ) throws -> [UUID: DateInterval] {
        let always = DateInterval(start: .distantPast, end: .distantFuture)
        return Dictionary(
            uniqueKeysWithValues: try journal.periodComments(for: person, in: always).map {
                ($0.comment.id, $0.days)
            })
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
        reply.marks = [.init(id: UUID(), song: basketCaseInReport, status: "ableToPlay")]

        // Act: taken in twice
        let added = try reply.takeIn(to: journal, songs: library)
        let again = try reply.takeIn(to: journal, songs: library)
        let pending = try journal.pendingSuggestions(for: sam)
        for suggestion in pending { try journal.accept(suggestion, for: sam, at: Self.monday) }

        // Assert
        #expect(added == .init(brought: 3, takenBack: 0) && again == .nothing)
        #expect(try journal.comments(for: sam).map(\.text) == ["Nice and even"])
        #expect(pending.count == 2)
        #expect(try journal.statuses(for: sam)[basketCase] == .ableToPlay)
        let goals = try journal.goals(for: sam, on: Self.monday + 7 * 86_400)
        #expect(goals.map(\.aim) == [.words("Verse at 90 BPM")])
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
        try reply.takeIn(to: journal, songs: [])

        // Assert: on the day, about no one session
        let comment = try #require(try journal.comments(for: sam).first)
        #expect(comment.subject == .day(DayNumber(Self.monday, in: .current)))
        #expect(comment.text == "At 0:42 in the take: lovely tone")
    }

    @Test func aCommentOnAllTheDaysComesBackOnThoseDays() throws {
        // Arrange: a reviewer comments on the report's days as a whole
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.comments = [.init(sessionID: nil, day: nil, text: "A steady week")]

        // Act
        try reply.takeIn(to: journal, songs: [])

        // Assert: about the report's days, not one day nor one session
        let comment = try #require(try journal.comments(for: sam).first)
        #expect(comment.subject == .period(Self.week))
        #expect(try Self.commentDays(in: journal, for: sam) == [comment.id: Self.week])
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
            ReportComment.Incoming(
                replyItemID: UUID(), author: "Ms. Lee", text: "A steady two weeks",
                subject: .period(DateInterval(start: first, end: end(dec12)))),
            for: sam, sentAt: dec12, at: dec12)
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
            ReportComment.Incoming(
                replyItemID: UUID(), author: "Ms. Lee", text: "Good",
                subject: .period(DateInterval(start: dec1, duration: 86_400))),
            for: sam, sentAt: dec1, at: dec1)
        let december = try #require(calendar.dateInterval(of: .month, for: dec1))

        // Act
        let comments = try journal.periodComments(for: sam, in: december)

        // Assert
        #expect(comments.map { $0.heading(calendar: calendar) } == ["Ms. Lee, Dec 1"])
    }

    @Test func aDeclinedSuggestionChangesNothing() throws {
        // Arrange
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.marks = [.init(id: UUID(), song: basketCaseInReport, status: "fullyLearned")]
        try reply.takeIn(to: journal, songs: library)

        // Act
        for suggestion in try journal.pendingSuggestions(for: sam) {
            try journal.decline(suggestion)
        }

        // Assert
        #expect(try journal.statuses(for: sam)[basketCase] == .workingOn)
        #expect(try journal.pendingSuggestions(for: sam).isEmpty)
    }

    @Test func aCommentOnASessionComesBackAboutIt() throws {
        // Arrange: on the session, which also names its day
        let (journal, sam) = try Self.journal()
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)
        var reply = report.reply(by: "Ms. Lee")
        let session = try #require(report.sessions.first)
        reply.comments = [.init(sessionID: session.id, day: Self.monday, text: "Nice and even")]

        // Act
        try reply.takeIn(to: journal, songs: [])

        // Assert: about the session, not its day
        let comment = try #require(try journal.comments(for: sam).first)
        #expect(comment.subject == .session(session.id))
    }

    @Test func aCommentOnAnotherPersonsSessionIsRefused() throws {
        // Arrange: Sam's reply names Alex's session, as a reply edited by
        // hand might
        let (journal, sam) = try Self.journal()
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let alexs = try journal.startSession(
            for: alex, song: basketCase, steps: [(.song, 10)], at: Self.monday)
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week)
            .reply(by: "Ms. Lee")
        reply.comments = [.init(sessionID: alexs.id, day: nil, text: "Nice and even")]

        // Act
        let taken = try reply.takeIn(to: journal, songs: [])

        // Assert: nothing taken in, for either of them
        #expect(taken == .nothing)
        #expect(try journal.comments(for: sam).isEmpty)
        #expect(try journal.comments(for: alex).isEmpty)
        #expect(try journal.invariantViolations() == [])
    }

    /// A reply comes in whole or not at all: an item the journal refuses
    /// leaves out what came before it too, so opening it again once the
    /// cause is gone brings it all.
    @Test func aReplyThatCantComeInWholeBringsNothing() throws {
        // Arrange: a comment, then a mark on a song the journal has no
        // record of
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.comments = [.init(sessionID: nil, day: Self.monday, text: "Nice and even")]
        let songB = SongID()
        reply.marks = [.init(song: .init(id: songB, name: "Song B"), status: "ableToPlay")]

        // Act
        let taken = Result { try reply.takeIn(to: journal, songs: [songB]) }

        // Assert
        #expect(throws: Journal.Failure.songUnknown) { try taken.get() }
        #expect(try journal.comments(for: sam).isEmpty)
        #expect(try journal.pendingSuggestions(for: sam).isEmpty)
    }

    @Test func removingAPersonRemovesTheirRepliesAlone() async throws {
        // Arrange: a reply to Sam's week and one to Ana's, each with a
        // comment, a mark and a goal taken back
        let (journal, sam) = try Self.journal()
        let ana = try journal.addPerson(named: "Ana", role: .student)
        for person in [sam, ana] {
            var reply = try PracticeReport.make(from: journal, for: person, in: Self.week).reply(
                by: "Ms. Lee")
            reply.comments = [.init(sessionID: nil, day: Self.monday, text: "Nice")]
            reply.marks = [.init(id: UUID(), song: basketCaseInReport, status: "ableToPlay")]
            reply.takenBack = [UUID()]
            try reply.takeIn(to: journal, songs: library)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Ana's alone are left
        #expect(try journal.rowCounts()["ReportComment"] == 1)
        #expect(try journal.rowCounts()["ReportSuggestion"] == 1)
        #expect(try journal.comments(for: ana).map(\.text) == ["Nice"])
        #expect(try journal.pendingSuggestions(for: ana).map(\.status) == [.ableToPlay])
    }

    @Test func aReportIsNotAReplyAndStrangersAreRefused() throws {
        // Arrange
        let (journal, sam) = try Self.journal()
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)
        let other = try Journal(storage: .inMemory)
        try other.know(basketCase)

        // Act & Assert
        #expect(throws: PracticeReport.ReplyFailure.notAReply) {
            try report.takeIn(to: journal, songs: [])
        }
        #expect(throws: PracticeReport.ReplyFailure.unknownPerson) {
            try report.reply(by: "Ms. Lee").takeIn(to: other, songs: [])
        }
    }
}
