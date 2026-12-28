import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// What a reviewer takes out of a reply after sending it, sent again: a
/// comment cleared, a goal removed, a mark put back as the report has it.
@MainActor
struct ReplyTakeBackTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)
    private static let basketCase = SongID()
    /// The library holding Basket Case.
    private static let library: Set<SongID> = [basketCase]
    /// Basket Case as the report names it.
    private static let basketCaseInReport = PracticeReport.Song(
        id: basketCase, name: "Basket Case")

    /// What is taken out, and what it was in the person's journal.
    enum TakenOut: String, CaseIterable, Sendable {
        case comment, goal
        case mark = "status"
    }

    /// Sam's journal with a session on Monday, on Basket Case, which they
    /// are working on, and a reply with a comment, a goal and a mark,
    /// sent on Tuesday and taken in.
    @MainActor
    private struct Sent {
        let journal: Journal
        let sam: Person
        let report: PracticeReport
        var draft = ReplyDraft()

        init() throws {
            let monday = ReplyTakeBackTests.monday
            journal = try Journal(storage: .inMemory)
            try journal.know(ReplyTakeBackTests.basketCase, titled: "Basket Case")
            sam = try journal.addPerson(named: "Sam", role: .student)
            let session = try journal.startSession(
                for: sam, song: ReplyTakeBackTests.basketCase,
                steps: [(.song, 10)], at: monday)
            try journal.finish(session, at: monday + 600, pausedSeconds: 0)
            try journal.setStatus(
                .workingOn, of: ReplyTakeBackTests.basketCase, for: sam, at: monday)
            report = try PracticeReport.make(
                from: journal, for: sam, in: ReplyTakeBackTests.week)
            draft[day: monday] = "Lovely tone"
            draft.suggestedGoals = [.init(day: monday + 3 * 86_400, text: "Slow chorus")]
            draft.mark(ReplyTakeBackTests.basketCaseInReport, as: "ableToPlay")
            try send(on: 1)
        }

        /// Sends the draft `days` after Monday, and takes it in.
        @discardableResult
        func send(on days: Double) throws -> IncomingReply.TakenIn {
            try draft.reply(
                to: report, by: "Ms. Lee", at: ReplyTakeBackTests.monday + days * 86_400
            )
            .takeIn(to: journal, songs: ReplyTakeBackTests.library)
        }

        /// Takes `takenOut` out of the draft.
        mutating func takeOut(_ takenOut: TakenOut) {
            switch takenOut {
            case .comment: draft[day: ReplyTakeBackTests.monday] = ""
            case .goal: draft.suggestedGoals = []
            case .mark: draft.mark(ReplyTakeBackTests.basketCaseInReport, as: "workingOn")
            }
        }

        /// What the person has from the reply, by kind, in order.
        func received() throws -> [String] {
            let comments = try journal.comments(for: sam).map { _ in TakenOut.comment.rawValue }
            let suggestions = try journal.pendingSuggestions(for: sam).map(\.kind.rawValue)
            return (comments + suggestions).sorted()
        }
    }

    @Test(arguments: TakenOut.allCases)
    func whatIsTakenOutAfterASendIsTakenBack(_ takenOut: TakenOut) throws {
        // Arrange
        var sent = try Sent()
        sent.takeOut(takenOut)

        // Act
        let changed = try sent.send(on: 2)

        // Assert: it alone is gone
        #expect(changed == .init(brought: 0, takenBack: 1))
        #expect(
            try sent.received()
                == TakenOut.allCases.map(\.rawValue).filter { $0 != takenOut.rawValue }.sorted())
    }

    @Test func anEarlierReplyOpenedAgainLeavesWhatWasTakenBack() throws {
        // Arrange: the Tuesday reply kept; the comment then taken out, and
        // that reply sent on Wednesday as a file and read back
        var sent = try Sent()
        let tuesday = sent.draft.reply(to: sent.report, by: "Ms. Lee", at: Self.monday + 86_400)
        sent.takeOut(.comment)
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "TakenBack-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: folder) }
        try sent.draft.reply(to: sent.report, by: "Ms. Lee", at: Self.monday + 2 * 86_400)
            .write(to: folder)
        try PracticeReport.read(from: folder).takeIn(
            to: sent.journal, songs: Self.library)

        // Act
        let changed = try tuesday.takeIn(to: sent.journal, songs: Self.library)

        // Assert: the comment stays taken back
        #expect(changed == .nothing)
        #expect(try sent.received() == ["goal", "status"])
    }

    @Test func aMarkAcceptedStaysAcceptedWhenTakenOut() throws {
        // Arrange: the mark accepted
        var sent = try Sent()
        let mark = try #require(
            try sent.journal.pendingSuggestions(for: sent.sam).first { $0.kind == .status })
        try sent.journal.accept(mark, for: sent.sam, at: Self.monday + 86_400)

        // Act: the mark taken out, and sent
        sent.takeOut(.mark)
        let changed = try sent.send(on: 2)

        // Assert: nothing went, and what the person chose stands
        #expect(changed == .nothing)
        #expect(try sent.journal.statuses(for: sent.sam)[Self.basketCase] == .ableToPlay)

        // Act: the same mark put back, and sent
        sent.draft.mark(ReplyTakeBackTests.basketCaseInReport, as: "ableToPlay")
        try sent.send(on: 3)

        // Assert: it was kept, answered, so it doesn't wait again
        #expect(try sent.journal.pendingSuggestions(for: sent.sam).map(\.kind) == [.goal])
    }

    /// Today keeps the suggestions it read; one a later reply took back
    /// while it showed is gone from the journal, and accepting it there
    /// adds nothing.
    @Test func aSuggestionTakenBackIsNotAcceptedFromAnOldList() throws {
        // Arrange: the goal as Today read it, then taken out and sent again
        var sent = try Sent()
        let held = try #require(
            try sent.journal.pendingSuggestions(for: sent.sam).first { $0.kind == .goal })
        sent.takeOut(.goal)
        try sent.send(on: 2)

        // Act
        try sent.journal.accept(held, for: sent.sam, at: Self.monday + 2 * 86_400)

        // Assert
        #expect(try sent.journal.goals(for: sent.sam, on: Self.monday + 2 * 86_400).isEmpty)
    }

    /// A reply is for one person: what it takes back is theirs alone,
    /// whatever identity it names.
    @Test func aReplyTakesBackOnlyItsOwnPersonsItems() throws {
        // Arrange: Ana's comment, named by a reply for Sam
        let sent = try Sent()
        let ana = try sent.journal.addPerson(named: "Ana", role: .student)
        let anas = ReportComment.Incoming(
            replyItemID: UUID(), author: "Ms. Lee", text: "Keep the wrist loose",
            subject: .day(DayNumber(Self.monday, in: .current)))
        try sent.journal.receive(anas, for: ana, sentAt: Self.monday)
        var reply = sent.draft.reply(to: sent.report, by: "Ms. Lee", at: Self.monday + 2 * 86_400)
        reply.takenBack = [anas.replyItemID]

        // Act
        try reply.takeIn(to: sent.journal, songs: Self.library)

        // Assert
        #expect(try sent.journal.comments(for: ana).map(\.text) == ["Keep the wrist loose"])
    }

    /// A reply comes from outside, and is for one person: one for Sam
    /// whose comment and goal carry the identities of Ana's leaves hers
    /// as they are, and isn't taken in.
    @Test func aReplyNeverChangesAnotherPersonsItems() throws {
        // Arrange: Ana's comment and goal, and a reply for Sam naming them
        let sent = try Sent()
        let ana = try sent.journal.addPerson(named: "Ana", role: .student)
        let comment = ReportComment.Incoming(
            replyItemID: UUID(), author: "Ms. Lee", text: "Keep the wrist loose",
            subject: .day(DayNumber(Self.monday, in: .current)))
        try sent.journal.receive(comment, for: ana, sentAt: Self.monday)
        let goal = ReportSuggestion.Incoming(
            replyItemID: UUID(), author: "Ms. Lee",
            proposal: .goal(.words("Slow verse"), dueBy: DayNumber(Self.monday, in: .current)))
        try sent.journal.receive(goal, for: ana, sentAt: Self.monday)
        var reply = sent.draft.reply(to: sent.report, by: "Ms. Lee", at: Self.monday + 2 * 86_400)
        reply.comments = [
            PracticeReport.Comment(
                id: comment.replyItemID, sessionID: nil, day: Self.monday, text: "Mine now")
        ]
        reply.suggestedGoals = [.init(id: goal.replyItemID, day: Self.monday, text: "Mine now")]

        // Act
        let changed = try reply.takeIn(to: sent.journal, songs: Self.library)

        // Assert
        #expect(changed == .nothing)
        #expect(try sent.journal.comments(for: ana).map(\.text) == ["Keep the wrist loose"])
        #expect(try sent.journal.pendingSuggestions(for: ana).map(\.aim) == [.words("Slow verse")])
    }
}
